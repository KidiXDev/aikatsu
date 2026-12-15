import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../party.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';
import 'onboarding.dart';

/// Called once the app's first frame is ready; nothing downloads without asking.
/// One dialog at a time: plugin updates can wait for the new version.
Future<void> checkUpdatesOnOpen(BuildContext context) async {
  if (Api.setting('autoCheckAppUpdates') == 'true') {
    try {
      final release = await Api.call('checkAppUpdate');
      if (release['newer'] == true) {
        if (context.mounted) await offerAppUpdate(context, release);
        return;
      }
    } catch (_) {
      // Offline: the plugin check below stays quiet too.
    }
  }
  if (context.mounted) await checkPluginUpdatesOnOpen(context);
}

/// release: checkAppUpdate's result.
Future<void> offerAppUpdate(BuildContext context, Map<String, dynamic> release) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => _AppUpdateDialog(release));

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog(this.release);

  final Map<String, dynamic> release;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  static const _platform = MethodChannel('io.github.kidixdev.aikatsu/update');
  StreamSubscription<(String, dynamic)>? _sub;
  double? _progress; // set while downloading

  @override
  void initState() {
    super.initState();
    _sub = Api.pushed.listen((e) {
      if (e.$1 != 'appUpdate' || !mounted) return;
      final total = toInt(e.$2['total']);
      setState(() => _progress = total > 0 ? toInt(e.$2['done']) / total : 0);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _openPage() => _platform.invokeMethod('open', {'url': widget.release['page']}).ignore();

  Future<void> _update() async {
    if (widget.release['installable'] != true) {
      _openPage();
      Navigator.pop(context);
      return;
    }
    try {
      // Android asks once to let Aikatsu install apps; ask before downloading.
      if (await _platform.invokeMethod<bool>('canInstall') != true) {
        toast('Allow Aikatsu to install apps, then tap Update again.');
        return;
      }
      setState(() => _progress = 0);
      final result = await Api.call('installAppUpdate');
      await _platform.invokeMethod('install', {'path': result['apk']});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _progress = null);
      toast("Couldn't update: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _progress != null;
    final release = widget.release;
    final notes = plainNotes('${release['notes'] ?? ''}');
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text('Aikatsu ${release['version']} is available'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              busy
                  ? 'Downloading… ${(_progress! * 100).round()}%'
                  : 'You have ${release['current']}. '
                        '${release['installable'] == true ? 'Android asks you to confirm the install.' : 'Download it from the release page.'}',
            ),
            if (!busy && notes.isNotEmpty) ...[const SizedBox(height: 16), _Changelog(notes)],
            if (busy) ...[const SizedBox(height: 16), LinearProgressIndicator(value: _progress)],
          ],
        ),
        actions: [
          if (notes.isEmpty) TextButton(onPressed: _openPage, child: const Text("What's new")),
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Later')),
          TextButton(onPressed: busy ? null : _update, child: Text(release['installable'] == true ? 'Update' : 'Download')),
        ],
      ),
    );
  }
}

class _Changelog extends StatelessWidget {
  const _Changelog(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 240),
    child: SingleChildScrollView(child: SelectableText(text, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
  );
}

/// Checks never install plugins.
Future<void> checkPluginUpdatesOnOpen(BuildContext context) async {
  if (Api.setting('autoCheckPluginUpdates') != 'true') return;
  try {
    final repos = await Api.call('checkPluginUpdates') as List;
    final count = repos.fold<int>(0, (n, r) => n + toInt(r['updates']));
    if (!context.mounted || count == 0) return;
    final notes = [
      for (final r in repos)
        for (final p in r['plugins'] as List)
          if (p['updateAvailable'] == true) '• ${p['name']} v${p['newVersion']}${p['changelog'] != null ? ': ${p['changelog']}' : ''}',
    ].join('\n');
    final review = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$count plugin update${count == 1 ? '' : 's'} available'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Open Plugins to review and download updates.'),
            if (notes.isNotEmpty) ...[const SizedBox(height: 16), _Changelog(notes)],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('View updates')),
        ],
      ),
    );
    if (review == true && context.mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const _PluginsPage()));
    }
  } catch (_) {
    // An offline launch should still open normally; Plugins shows the check error.
  }
}

/// `fields` are (label, secret). The error from `run` shows under the last of them. `confirm` adds a field, with that
/// label, that must repeat the last one; `run` still gets only `fields`' values.
Future<bool> _form(
  BuildContext context,
  String title,
  String actionLabel,
  List<(String, bool)> fields,
  Future<void> Function(List<String>) run, {
  String? message,
  String? confirm,
}) async {
  final all = [...fields, if (confirm != null) (confirm, true)];
  final values = List.filled(all.length, '');
  final shown = List.filled(all.length, false);
  String error = '';
  bool busy = false;
  return await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) {
            final last = fields.length - 1;
            final repeat = confirm == null ? '' : values.last;
            final matches = confirm == null || repeat == values[last];
            final mismatch = confirm != null && mismatched(values[last], repeat);
            final ready = !busy && values.every((v) => v.trim().isNotEmpty) && matches;
            Future<void> submit() async {
              if (!ready) return;
              setDialogState(() {
                busy = true;
                error = '';
              });
              try {
                await run(values.sublist(0, fields.length));
                if (context.mounted) Navigator.pop(context, true);
              } catch (e) {
                if (context.mounted) {
                  setDialogState(() {
                    busy = false;
                    error = '$e';
                  });
                }
              }
            }

            return AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 16,
                  children: [
                    if (message != null) Text(message),
                    for (final (i, (label, secret)) in all.indexed)
                      TextField(
                        autofocus: i == 0,
                        autocorrect: false,
                        enableSuggestions: !secret,
                        obscureText: secret && !shown[i],
                        textInputAction: i < all.length - 1 ? TextInputAction.next : TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: label,
                          errorText: i == last && error.isNotEmpty
                              ? error
                              : i == fields.length && mismatch
                              ? "Passwords don't match"
                              : null,
                          errorMaxLines: 3,
                          suffixIcon: secret ? revealButton(shown[i], () => setDialogState(() => shown[i] = !shown[i])) : null,
                        ),
                        onChanged: (v) => setDialogState(() => values[i] = v),
                        onSubmitted: (_) => submit(),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                TextButton(onPressed: ready ? submit : null, child: Text(busy ? 'Please wait…' : actionLabel)),
              ],
            );
          },
        ),
      ) ??
      false;
}

/// "just now", "5 min ago", "3 h ago", else the date.
String _ago(BuildContext context, int at) {
  final time = DateTime.fromMillisecondsSinceEpoch(at * 1000);
  final mins = DateTime.now().difference(time).inMinutes;
  if (mins < 1) return 'just now';
  if (mins < 60) return '$mins min ago';
  return mins < 1440 ? '${mins ~/ 60} h ago' : MaterialLocalizations.of(context).formatShortDate(time);
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Map<String, dynamic> _s = Api.get('settings');
  Map<String, dynamic> _account = Api.get('syncStatus');
  Map<String, dynamic> _trackers = Api.get('trackers');
  StreamSubscription<(String, dynamic)>? _pushSub;
  final List<dynamic> _modes = Api.get('anime4kModes');
  bool _shadersInstalled = Api.get('anime4kInstalled');
  bool _installingShaders = false;
  double _shaderProgress = 0;
  bool _showTmdb = false;
  bool _checkingApp = false;

  @override
  void initState() {
    super.initState();
    _pushSub = Api.pushed.listen((e) {
      if (!mounted) return;
      if (e.$1 == 'plugins') setState(() {});
      if (e.$1 == 'anime4k') setState(() => _shaderProgress = toDouble(e.$2['progress']));
      if (e.$1 == 'tracker') setState(() => _trackers = Map<String, dynamic>.from(e.$2));
      if (e.$1 == 'sync') {
        setState(() {
          _account = Map<String, dynamic>.from(e.$2);
          if (e.$2['settings'] == true) _s = Api.get('settings');
        });
      }
    });
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    super.dispose();
  }

  bool get _signedIn => _account['signedIn'] == true;

  String get _syncedLabel {
    final at = toInt(_account['lastSync']);
    return at == 0 ? 'Not synced yet' : 'Synced ${_ago(context, at)}';
  }

  Future<void> _syncNow() async {
    setState(() => _account = {..._account, 'syncing': true});
    try {
      final status = await Api.call('syncNow');
      if (mounted) setState(() => _account = Map<String, dynamic>.from(status));
    } catch (e) {
      toast('$e');
    }
  }

  String get _host => '${_account['server']}'.replaceFirst(RegExp(r'^https?://'), '');

  Future<void> _changeServer() async {
    String url = '${_account['server']}', error = '';
    final status = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> save(String value) async {
            try {
              final st = await Api.call('syncSetServer', {'server': value});
              if (context.mounted) Navigator.pop(context, Map<String, dynamic>.from(st));
            } catch (e) {
              if (context.mounted) setDialogState(() => error = '$e');
            }
          }

          return AlertDialog(
            title: const Text('Server'),
            content: TextFormField(
              initialValue: url,
              autofocus: true,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Custom server',
                hintText: 'Empty uses the default',
                errorText: error.isEmpty ? null : error,
                errorMaxLines: 3,
              ),
              onChanged: (v) => setDialogState(() => url = v),
              onFieldSubmitted: (_) => save(url),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              TextButton(onPressed: () => save(url), child: const Text('Save')),
            ],
          );
        },
      ),
    );
    if (status != null && mounted) setState(() => _account = status);
  }

  Future<void> _signIn({required bool create}) async {
    if (await signIn(context, create: create) && mounted) setState(() => _account = Api.get('syncStatus'));
  }

  Future<void> _accountAction(String action) async {
    switch (action) {
      case 'password':
        final done = await _form(
          context,
          'Change password',
          'Change',
          [('Current password', true), ('New password', true)],
          (v) => Api.call('syncChangePassword', {'current': v[0], 'password': v[1]}),
          message: 'Other devices will be signed out.',
          confirm: 'Confirm new password',
        );
        if (done) toast('Password changed');
      case 'signOut':
        if (!await confirm(context, 'Sign out?', 'Your history stays on this device.', 'Sign out')) return;
        final status = await Api.call('syncSignOut');
        if (mounted) setState(() => _account = Map<String, dynamic>.from(status));
      case 'delete':
        final done = await _form(
          context,
          'Delete account?',
          'Delete',
          [('Password', true)],
          (v) => Api.call('syncDeleteAccount', {'password': v[0]}),
          message: 'Your synced data will be deleted from the server.',
        );
        if (done && mounted) {
          setState(() => _account = Api.get('syncStatus'));
          toast('Account deleted');
        }
    }
  }

  List<String> get _disabled => '${_s['disabledSources']}'.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

  String get _sourcesSummary {
    final all = Api.get('sources') as List;
    final on = all.where((p) => !_disabled.contains(p['key'])).length;
    final noun = all.length == 1 ? 'source' : 'sources';
    return all.isEmpty ? 'None installed' : (on == all.length ? '${all.length} $noun' : '$on of ${all.length} $noun on');
  }

  Future<void> _connect(String service) async {
    try {
      final r = await Api.call('trackerLogin', {'service': service});
      await const MethodChannel('io.github.kidixdev.aikatsu/update').invokeMethod('open', {'url': r['url']});
    } catch (e) {
      toast('$e');
    }
  }

  void _set(String key, Object value) {
    Api.setSetting(key, value);
    setState(() => _s = Api.get('settings'));
  }

  String get _anime4kName => (_modes.firstWhere((m) => m['key'] == _s['anime4k'], orElse: () => null)?['name'] as String?) ?? 'Off';

  Future<void> _pickAnime4k() async {
    final current = '${_s['anime4k']}';
    final key = await pickFrom(context, 'Sharpen video', [
      ('Off', 'off', current.isEmpty || current == 'off'),
      for (final m in _modes) (m['name'] as String, m['key'] as String, current == m['key']),
    ]);
    if (key != null) _set('anime4k', key);
  }

  /// One of a few values, splitting the row evenly so it fits exactly.
  Widget _segments(String key, List<(String, String)> options) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: SegmentedButton<String>(
      expandedInsets: EdgeInsets.zero,
      showSelectedIcon: false,
      segments: [for (final (value, label) in options) ButtonSegment(value: value, label: Text(label))],
      selected: {'${_s[key]}'},
      onSelectionChanged: (v) => _set(key, v.first),
    ),
  );

  Future<void> _checkAppUpdate() async {
    setState(() => _checkingApp = true);
    try {
      final release = await Api.call('checkAppUpdate');
      if (!mounted) return;
      if (release['newer'] == true) {
        await offerAppUpdate(context, release);
      } else {
        toast('Aikatsu ${release['current']} is up to date');
      }
    } catch (e) {
      toast('$e');
    } finally {
      if (mounted) setState(() => _checkingApp = false);
    }
  }

  String get _devicesSummary {
    final n = (Api.get('lanDevices') as List).length;
    return n == 0 ? 'None yet' : '$n device${n == 1 ? '' : 's'}';
  }

  Future<void> _openDevices() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const _DevicesPage()));
    if (mounted) setState(() {});
  }

  Future<void> _openPlugins() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const _PluginsPage()));
    if (mounted) setState(() => _s = Api.get('settings'));
  }

  Future<void> _installShaders() async {
    setState(() {
      _shaderProgress = 0;
      _installingShaders = true;
    });
    try {
      await Api.call('installShaders', {'gan': false});
      _shadersInstalled = true;
    } catch (e) {
      toast('$e');
    }
    if (mounted) setState(() => _installingShaders = false);
  }

  Future<void> _showOnboarding() async {
    await Navigator.push(context, MaterialPageRoute(builder: (context) => OnboardingPage(onDone: () => Navigator.pop(context))));
    if (mounted) setState(() => _account = Api.get('syncStatus'));
  }

  void _showLogs() {
    String logs = '', error = '';
    bool exporting = false;
    void load() {
      try {
        logs = Api.get('logTail') as String;
        error = '';
      } catch (e) {
        error = '$e';
      }
    }

    load();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SizedBox(
          width: double.infinity,
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(child: Text('Logs', style: Theme.of(context).textTheme.titleLarge)),
                      IconButton(
                        tooltip: 'Export log',
                        icon: const Icon(Icons.save_alt_rounded),
                        onPressed: exporting
                            ? null
                            : () async {
                                setSheetState(() => exporting = true);
                                try {
                                  final saved = await const MethodChannel('io.github.kidixdev.aikatsu/logs')
                                      .invokeMethod<bool>('exportLog', {'contents': Api.get('logReport')});
                                  if (context.mounted && saved == true) toast('Log saved. Attach the .txt file to your GitHub issue.');
                                } catch (e) {
                                  if (context.mounted) toast("Couldn't export log: $e");
                                } finally {
                                  if (context.mounted) setSheetState(() => exporting = false);
                                }
                              },
                      ),
                      IconButton(tooltip: 'Refresh logs', icon: const Icon(Icons.refresh_rounded), onPressed: () => setSheetState(load)),
                      IconButton(tooltip: 'Close logs', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                ),
                Expanded(
                  child: error.isNotEmpty || logs.trim().isEmpty
                      ? SingleChildScrollView(
                          child: EmptyState(
                            face: error.isNotEmpty ? '(×﹏×)' : '(˘▾˘)',
                            error: error.isNotEmpty,
                            title: error.isNotEmpty ? "Couldn't load logs" : 'No log entries yet',
                            message: error.isNotEmpty
                                ? 'Try refreshing. If this continues, restart the app.'
                                : 'Nothing has been recorded this session. Use the app, then refresh to check again.',
                            details: error,
                          ),
                        )
                      : SingleChildScrollView(
                          reverse: true, // newest lines at the bottom, in view
                          padding: const EdgeInsets.all(16),
                          child: SelectableText(logs, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110), // clearance for bottom nav
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: StateBand(
            icon: Icons.tune_rounded,
            title: 'Settings',
            active: _signedIn,
            subtitle: 'Playback, sources, appearance & sync',
          ),
        ),

        _SettingsGroup(
          title: 'Sync',
          icon: Icons.sync_rounded,
          children: [
            if (_signedIn)
              ListTile(
                title: Text('Signed in as ${_account['username']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(text([_account['error'], _syncedLabel])),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _account['syncing'] == true
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : IconButton(icon: const Icon(Icons.sync_rounded), tooltip: 'Sync now', onPressed: _syncNow),
                    PopupMenuButton<String>(
                      onSelected: _accountAction,
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'password', child: Text('Change password')),
                        PopupMenuItem(value: 'signOut', child: Text('Sign out')),
                        PopupMenuItem(value: 'delete', child: Text('Delete account')),
                      ],
                    ),
                  ],
                ),
              )
            else ...[
              ListTile(
                title: const Text('Not signed in', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: '${_account['error']}'.isEmpty ? null : Text('${_account['error']}'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(onPressed: () => _signIn(create: true), child: const Text('Create account')),
                    FilledButton.tonal(onPressed: () => _signIn(create: false), child: const Text('Sign in')),
                  ],
                ),
              ),
            ],
            if (_signedIn)
              ListTile(
                title: const Text('Join a party', style: TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.group_add_rounded),
                onTap: () => askToJoin(context),
              ),
            if (_signedIn)
              ListTile(
                title: const Text('Devices', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_devicesSummary),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                onTap: _openDevices,
              ),
            ListTile(
              title: const Text('Server', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_host.isEmpty ? 'Default' : _host),
              trailing: TextButton(onPressed: _signedIn ? null : _changeServer, child: const Text('Change')),
            ),
          ],
        ),

        _SettingsGroup(
          title: 'Tracking',
          icon: Icons.bookmark_rounded,
          children: [
            for (final (key, name) in const [('anilist', 'AniList'), ('mal', 'MyAnimeList')])
              ListTile(
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(text([_trackers[key]?['error'], _trackers[key]?['user'], 'Not connected'])),
                trailing: text([_trackers[key]?['user']]).isNotEmpty
                    ? TextButton(
                        onPressed: () => setState(() => _trackers = Api.get('trackerLogout', {'service': key})),
                        child: const Text('Disconnect'),
                      )
                    : FilledButton.tonal(onPressed: () => _connect(key), child: const Text('Connect')),
              ),
            SwitchListTile(
              title: const Text('New episode alerts', style: TextStyle(fontWeight: FontWeight.w600)),
              value: _s['airingAlerts'] == 'true',
              onChanged: (v) => _set('airingAlerts', v),
            ),
            SwitchListTile(
              title: const Text('Sub release alerts', style: TextStyle(fontWeight: FontWeight.w600)),
              value: _s['releaseAlerts'] == 'true',
              onChanged: (v) => _set('releaseAlerts', v),
            ),
          ],
        ),

        // Appearance Group
        _SettingsGroup(
          title: 'Appearance',
          icon: Icons.palette_rounded,
          children: [
            ListTile(
              title: const Text('Theme', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: _segments('theme', const [('system', 'System'), ('dark', 'Dark'), ('light', 'Light')]),
            ),
          ],
        ),

        // Playback Group
        _SettingsGroup(
          title: 'Playback',
          icon: Icons.play_circle_rounded,
          children: [
            SwitchListTile(
              title: const Text('Autoplay next episode', style: TextStyle(fontWeight: FontWeight.w600)),
              value: _s['autoplay'] == 'true',
              onChanged: (v) => _set('autoplay', v),
            ),
            SwitchListTile(
              title: const Text('Skip intro & outro', style: TextStyle(fontWeight: FontWeight.w600)),
              value: _s['autoSkip'] == 'true',
              onChanged: (v) => _set('autoSkip', v),
            ),
            ListTile(
              title: const Text('Preferred quality', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: _segments('quality', const [('best', 'Auto'), ('1080p', '1080p'), ('720p', '720p'), ('480p', '480p')]),
            ),
            ListTile(
              title: const Text('Sharpen video (Anime4K)', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: _installingShaders
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(value: _shaderProgress),
                    )
                  : Text(_anime4kName),
              trailing: _shadersInstalled
                  ? const Icon(Icons.arrow_forward_ios_rounded, size: 16)
                  : FilledButton.tonal(
                      onPressed: _installingShaders ? null : _installShaders,
                      child: Text(_installingShaders ? '${(_shaderProgress * 100).round()}%' : 'Download'),
                    ),
              onTap: _pickAnime4k,
            ),
          ],
        ),

        // Sources Group
        _SettingsGroup(
          title: 'Sources',
          icon: Icons.public_rounded,
          children: [
            ListTile(
              title: const Text('Plugins', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_sourcesSummary),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
              onTap: _openPlugins,
            ),
            SwitchListTile(
              title: const Text('Check for plugin updates on startup', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Updates are downloaded only when you choose.'),
              value: _s['autoCheckPluginUpdates'] == 'true',
              onChanged: (v) => _set('autoCheckPluginUpdates', v),
            ),
          ],
        ),

        // Downloads Group
        _SettingsGroup(
          title: 'Downloads',
          icon: Icons.download_rounded,
          children: [
            ListTile(
              title: const Text('TMDB API key', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextFormField(
                  initialValue: '${_s['tmdbKey']}',
                  obscureText: !_showTmdb,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    hintText: 'Optional',
                    suffixIcon: revealButton(_showTmdb, () => setState(() => _showTmdb = !_showTmdb)),
                  ),
                  onChanged: (v) => Api.setSetting('tmdbKey', v.trim()),
                ),
              ),
            ),
          ],
        ),

        _SettingsGroup(
          title: 'Updates',
          icon: Icons.system_update_rounded,
          children: [
            SwitchListTile(
              title: const Text('Check for Aikatsu updates on startup', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Asks before downloading anything.'),
              value: _s['autoCheckAppUpdates'] == 'true',
              onChanged: (v) => _set('autoCheckAppUpdates', v),
            ),
            ListTile(
              title: const Text('Aikatsu updates', style: TextStyle(fontWeight: FontWeight.w600)),
              trailing: TextButton(
                onPressed: _checkingApp ? null : _checkAppUpdate,
                child: Text(_checkingApp ? 'Checking…' : 'Check now'),
              ),
            ),
          ],
        ),

        // Other Group
        _SettingsGroup(
          title: 'Other',
          icon: Icons.tune_rounded,
          children: [
            SwitchListTile(
              title: const Text('Developer Mode', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Enables advance feature'),
              value: _s['developerMode'] == 'true',
              onChanged: (v) async {
                if (v &&
                    !await confirm(
                      context,
                      'Turn on Developer Mode?',
                      'It adds experimental features and debugging tools that can be unstable. '
                          "Turn it on only if you know what you're doing.",
                      'Turn on',
                    )) {
                  return;
                }
                if (mounted) _set('developerMode', v);
              },
            ),
            SwitchListTile(
              title: const Text('Debug logging', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Applies after a restart.'),
              value: _s['debug'] == 'true',
              onChanged: (v) => _set('debug', v),
            ),
            if (_s['developerMode'] == 'true')
              ListTile(
                title: const Text('Logs', style: TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                onTap: _showLogs,
              ),
            if (_s['developerMode'] == 'true')
              ListTile(
                title: const Text('Onboarding', style: TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                onTap: _showOnboarding,
              ),
            ListTile(
              title: const Text('Cache', style: TextStyle(fontWeight: FontWeight.w600)),
              trailing: TextButton(
                onPressed: () {
                  Api.get('clearCache');
                  toast('Cache cleared');
                },
                child: const Text('Clear'),
              ),
            ),
          ],
        ),

        // Brand & Version Footer
        Container(
          margin: const EdgeInsets.only(top: 4, bottom: 16),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
          decoration: BoxDecoration(
            color: context.aikatsu.bandColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.fromBorderSide(context.aikatsu.bandBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              const Positioned.fill(child: SakuraBackdrop(blossomSize: 104)),
              Center(
                child: Column(
                  children: [
                    ScallopBadge(
                      size: 52,
                      lobes: 8,
                      color: c.primaryContainer,
                      borderColor: c.primary.withValues(alpha: 0.35),
                      child: SakuraBlossom(size: 28, petalColor: c.primary, centerColor: c.tertiary),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Aikatsu ${Api.get('version')}',
                      style: const TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    Text('GPL-3.0 License  ·  (ﾉ´ヮ`)ﾉ*: ･ﾟ', style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: () => const MethodChannel(
                        'io.github.kidixdev.aikatsu/update',
                      ).invokeMethod('open', {'url': 'https://github.com/KidiXDev/aikatsu'}).ignore(),
                      icon: const GithubMark(size: 18),
                      label: const Text('GitHub'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Plugin repos and the sources each brings, opened from Settings.
class _PluginsPage extends StatefulWidget {
  const _PluginsPage();

  @override
  State<_PluginsPage> createState() => _PluginsPageState();
}

class _PluginsPageState extends State<_PluginsPage> {
  List<dynamic> _repos = Api.get('repos');
  String? _operation;
  bool get _syncing => _operation != null;
  StreamSubscription<(String, dynamic)>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = Api.pushed.listen((e) {
      if (e.$1 == 'plugins' && mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _refresh() => setState(() => _repos = Api.get('repos'));

  List<String> get _disabled => Api.setting('disabledSources').split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
  int get _updates => _repos.fold<int>(0, (n, r) => n + toInt(r['updates']));

  void _toggle(String key, bool on) {
    Api.setSetting('disabledSources', [..._disabled.where((k) => k != key), if (!on) key].join(','));
    setState(() {});
  }

  Future<void> _runOperation(String label, Future<void> Function() run) async {
    if (!mounted || _syncing) return;
    setState(() => _operation = label);
    try {
      await run();
    } catch (e) {
      if (mounted) toast('$e');
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  Future<void> _checkUpdates({bool download = false}) {
    final label = download ? 'Downloading and installing updates…' : 'Checking for plugin updates…';
    return _runOperation(label, () async {
      final result = await Api.call(download ? 'syncPlugins' : 'checkPluginUpdates');
      if (!mounted) return;
      setState(() => _repos = (download ? result['repos'] : result) as List);
      String message = 'Plugins are up to date';
      if (_repos.any((r) => r['error'] != null)) {
        message = download ? "Some repos couldn't update" : "Some repos couldn't be checked";
      } else if (download && result['updated'] == true) {
        message = 'Plugins updated';
      } else if (_updates > 0) {
        message = '$_updates plugin update${_updates == 1 ? '' : 's'} available';
      }
      toast(message);
    });
  }

  /// Asks for a GitHub link and returns what that repo holds; nothing is added yet.
  Future<Map<String, dynamic>?> _askRepo() {
    String url = '', error = '';
    bool busy = false;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> check() async {
            if (url.trim().isEmpty || busy) return;
            final route = ModalRoute.of(context);
            setDialogState(() {
              busy = true;
              error = '';
            });
            try {
              final preview = await Api.call('previewRepo', {'url': url.trim()});
              if (context.mounted && route?.isCurrent == true) Navigator.pop(context, Map<String, dynamic>.from(preview));
            } catch (e) {
              if (context.mounted && route?.isCurrent == true) {
                setDialogState(() {
                  busy = false;
                  error = '$e';
                });
              }
            }
          }

          return AlertDialog(
            title: const Text('Add plugins'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  readOnly: busy,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    hintText: 'https://github.com/user/repo',
                    errorText: error.isEmpty ? null : error,
                    errorMaxLines: 3,
                  ),
                  onChanged: (v) => url = v,
                  onSubmitted: (_) => check(),
                ),
                if (busy) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(semanticsLabel: 'Checking repository'),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              TextButton(onPressed: busy ? null : check, child: Text(busy ? 'Checking…' : 'Add')),
            ],
          );
        },
      ),
    );
  }

  /// Kyoko goes straight in; any other repo asks for trust first.
  Future<void> _add() async {
    final preview = await _askRepo();
    if (preview == null || !mounted) return;
    if (preview['official'] != true) {
      final names = [for (final p in preview['plugins'] as List) p['name']].join(', ');
      final ok = await confirm(
        context,
        'Trust this repo?',
        '${preview['short']} can see what you search and watch, open any website, and choose the videos you play. '
            'Only add repos you trust.${names.isEmpty ? '' : '\n\nAdds $names'}',
        'Trust and add',
      );
      if (!ok) return;
    }
    await _install(preview['url'] as String, preview['name'] as String);
  }

  Future<void> _install(String url, String name) {
    return _runOperation('Installing plugins from $name…', () async {
      final list = await Api.call('addRepo', {'url': url}) as List;
      if (!mounted) return;
      setState(() => _repos = list);
      toast(list.any((r) => r['url'] == url && r['error'] != null) ? 'Added $name; some plugins could not load' : 'Added $name');
    });
  }

  Future<void> _remove(Map<String, dynamic> repo) async {
    if (!await confirm(context, 'Remove ${repo['name']}?', 'Its sources will be removed from search.', 'Remove')) return;
    await _runOperation('Removing ${repo['name']}…', () async {
      final list = await Api.call('removeRepo', {'url': repo['url']}) as List;
      if (mounted) setState(() => _repos = list);
    });
  }

  void _addKyoko() => _install(Api.get('officialRepo') as String, 'Kyoko');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    const bold = TextStyle(fontWeight: FontWeight.w600);
    final operation = _operation;

    return Ambient(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Plugins'),
          actions: [
            if (_updates > 0)
              IconButton(
                tooltip: 'Download $_updates plugin update${_updates == 1 ? '' : 's'}',
                onPressed: _syncing ? null : () => _checkUpdates(download: true),
                icon: const Icon(Icons.download_rounded),
              ),
            IconButton(
              tooltip: 'Check for updates',
              onPressed: _syncing ? null : () => _checkUpdates(),
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (_updates > 0 && MediaQuery.sizeOf(context).width < 400)
              IconButton(tooltip: 'Add plugins', onPressed: _syncing ? null : _add, icon: const Icon(Icons.add_rounded))
            else
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.tonalIcon(
                  onPressed: _syncing ? null : _add,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add'),
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            if (operation != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(liveRegion: true, child: Text(operation, style: t.textTheme.bodyMedium)),
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                ),
              ),
            if (_repos.isNotEmpty || !_syncing)
              Expanded(
                child: _repos.isEmpty
                    ? EmptyState(
                        face: '(・・ )?',
                        title: 'No plugins',
                        message: 'Search needs at least one.',
                        action: FilledButton.tonal(onPressed: _addKyoko, child: const Text('Add Kyoko')),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          for (final repo in _repos)
                            _SettingsGroup(
                              title: repo['name'] as String,
                              icon: repo['official'] == true ? Icons.verified_rounded : Icons.extension_rounded,
                              children: [
                                for (final p in repo['plugins'] as List)
                                  p['loaded'] == true
                                      ? SwitchListTile(
                                          title: Text(p['name'] as String, style: bold),
                                          subtitle: p['updateAvailable'] == true
                                              ? Text(
                                                  p['changelog'] != null ? 'v${p['newVersion']}: ${p['changelog']}' : 'Update available',
                                                  maxLines: 3,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(color: c.primary),
                                                )
                                              : null,
                                          value: !_disabled.contains(p['key']),
                                          onChanged: (v) => _toggle(p['key'] as String, v),
                                        )
                                      : ListTile(
                                          title: Text(p['name'] as String, style: bold),
                                          subtitle: Text(
                                            p['compatible'] == true
                                                ? p['updateAvailable'] == true
                                                      ? 'Download to enable'
                                                      : "Couldn't load"
                                                : 'Needs a newer Aikatsu',
                                          ),
                                        ),
                                ListTile(
                                  title: Text(
                                    repo['error'] != null
                                        ? "Couldn't check or update"
                                        : '${repo['short']}${repo['official'] == true ? '' : '  ·  Third-party'}',
                                    style: t.textTheme.bodySmall?.copyWith(color: repo['error'] != null ? c.error : c.onSurfaceVariant),
                                  ),
                                  subtitle: repo['error'] != null
                                      ? Text('${repo['error']}', maxLines: 2, overflow: TextOverflow.ellipsis)
                                      : toInt(repo['updates']) > 0
                                      ? Text('${repo['updates']} plugin update${repo['updates'] == 1 ? '' : 's'} available')
                                      : null,
                                  trailing: TextButton(
                                    style: TextButton.styleFrom(foregroundColor: c.error),
                                    onPressed: _syncing ? null : () => _remove(Map<String, dynamic>.from(repo)),
                                    child: const Text('Remove'),
                                  ),
                                ),
                              ],
                            ),
                          if (!_repos.any((r) => r['official'] == true))
                            Center(
                              child: TextButton(onPressed: _syncing ? null : _addKyoko, child: const Text('Add Kyoko')),
                            ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The account's devices whose shared folders have loaded here; offline ones stay until forgotten.
class _DevicesPage extends StatefulWidget {
  const _DevicesPage();

  @override
  State<_DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<_DevicesPage> {
  List<dynamic> _devices = Api.get('lanDevices');
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (mounted) setState(() => _checking = true);
    try {
      final list = await Api.call('checkLanDevices') as List;
      if (mounted) setState(() => _devices = list);
    } catch (e) {
      toast('$e');
    }
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _forget(Map<String, dynamic> d) async {
    if (!await confirm(context, 'Forget ${d['name']}?', 'It comes back once its shared folders load again.', 'Forget')) return;
    Api.get('forgetLanDevice', {'id': d['id']});
    if (mounted) setState(() => _devices = _devices.where((x) => x['id'] != d['id']).toList());
  }

  Widget _tile(Map<String, dynamic> d) {
    final c = Theme.of(context).colorScheme;
    final online = !_checking && d['online'] == true;
    final shows = toInt(d['shows']);
    return ListTile(
      leading: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: online ? c.primaryContainer : c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(Icons.computer_rounded, color: online ? c.onPrimaryContainer : c.outline),
      ),
      title: Text('${d['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        _checking
            ? 'Checking…'
            : online
            ? 'Online · $shows show${shows == 1 ? '' : 's'}'
            : 'Offline · seen ${_ago(context, toInt(d['at']))}',
        style: online ? TextStyle(color: c.primary, fontWeight: FontWeight.w600) : null,
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (_) => _forget(Map<String, dynamic>.from(d)),
        itemBuilder: (_) => const [PopupMenuItem(value: 'forget', child: Text('Forget'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Ambient(
      child: Scaffold(
          backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Devices'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: 'Check again',
                onPressed: _checking ? null : _check,
                icon: _checking
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded),
              ),
            ),
          ],
        ),
        body: _devices.isEmpty
            ? EmptyState(
                face: _checking ? '(・・ )?' : '(˘▾˘)',
                title: _checking ? 'Looking for devices' : 'No devices yet',
                message: _checking ? '' : 'Turn on "Share your folders" on your PC. It shows up here once its folders load.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _SettingsGroup(
                    title: 'Shared folders',
                    icon: Icons.folder_shared_rounded,
                    children: [for (final d in _devices) _tile(Map<String, dynamic>.from(d))],
                  ),
                ],
              ),
      ),
    );
  }
}

/// A cozy grouped card for settings sections with a tonal squircle badge header.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.icon, required this.children});

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final aikatsu = context.aikatsu;
    final r = BorderRadius.circular(22);

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Row(
              children: [
                SquircleBadge(
                  size: 30,
                  radius: 10,
                  color: c.secondaryContainer,
                  child: Icon(icon, size: 16, color: c.onSecondaryContainer),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 14.5, color: c.onSurface),
                  ),
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(borderRadius: r, boxShadow: aikatsu.softShadow),
            child: Material(
              color: c.surfaceContainer,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: r,
                side: BorderSide(color: c.outlineVariant.withValues(alpha: 0.5), width: 1),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: 18, endIndent: 18, color: c.outlineVariant.withValues(alpha: 0.35)),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
