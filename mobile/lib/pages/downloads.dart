import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'library.dart';

const activeDownloadStates = {'queued', 'resolving', 'downloading', 'remuxing'};

/// One line on where a download is, shared by this page and the notification.
String downloadStatus(Map<String, dynamic> j) => switch (j['state']) {
  'failed' => Api.describe(j['error']),
  'downloading' => '${formatBytes(j['bytes'])} of ${formatBytes(j['total'])}  ·  ${formatBytes(j['speed'])}/s',
  'done' => 'Saved · Tap to play',
  'queued' => 'Queued',
  'resolving' => 'Finding video…',
  'remuxing' => 'Finishing…',
  'cancelled' => 'Cancelled',
  _ => '',
};

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  Map<int, dynamic> _jobs = {}; // id → job
  String _filter = 'all'; // all | active | finished
  late final StreamSubscription<(String, dynamic)> _sub;

  @override
  void initState() {
    super.initState();
    _reload();
    _sub = Api.pushed.listen((event) {
      final (kind, job) = event;
      if (kind == 'download') setState(() => _jobs[job['id']] = job);
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _jobs = {for (final j in Api.get('downloads') as List) j['id'] as int: j});

  void _play(Map<String, dynamic> job) {
    if (!playDownloaded(context, job['path'])) toast('That file is gone.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final jobs = _jobs.values.toList()..sort((a, b) => b['id'] - a['id']);
    final active = jobs.where((j) => activeDownloadStates.contains(j['state'])).toList();
    final history = jobs.where((j) => !activeDownloadStates.contains(j['state'])).toList();
    final hasFinished = history.isNotEmpty;
    final totalSpeed = active.fold<num>(0, (sum, j) => sum + toInt(j['speed']));
    final shown = switch (_filter) {
      'active' => active,
      'finished' => history,
      _ => jobs,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: StateBand(
            icon: active.isNotEmpty ? Icons.downloading_rounded : Icons.download_rounded,
            title: 'Downloads',
            active: active.isNotEmpty,
            subtitle: active.isNotEmpty
                ? '${active.length} active download${active.length == 1 ? '' : 's'}${totalSpeed > 0 ? '  ·  ${formatBytes(totalSpeed)}/s' : ''}'
                : jobs.isNotEmpty
                ? '${history.length} completed or stopped'
                : 'Save episodes from any anime page',
            actions: [
              if (hasFinished)
                TextButton.icon(
                  icon: const Icon(Icons.clear_all_rounded, size: 18),
                  label: const Text('Clear history'),
                  onPressed: () {
                    Api.get('clearDownloads');
                    _reload();
                  },
                ),
            ],
            bottom: jobs.isEmpty
                ? null
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: c.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (value, label, count) in [
                            ('all', 'All', jobs.length),
                            ('active', 'Active', active.length),
                            ('finished', 'Finished', history.length),
                          ])
                            BouncyTap(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => setState(() => _filter = value),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _filter == value ? c.primaryContainer : Colors.transparent,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      label,
                                      style: TextStyle(
                                        fontFamily: 'GoogleSansFlex',
                                        fontSize: 12.5,
                                        fontWeight: _filter == value ? FontWeight.w700 : FontWeight.w500,
                                        color: _filter == value ? c.onPrimaryContainer : c.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: _filter == value ? c.primary.withValues(alpha: 0.25) : c.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: TextStyle(
                                          fontFamily: 'GoogleSansFlex',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: _filter == value ? c.onPrimaryContainer : c.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 110),
                  child: EmptyState(
                    face: '( ˘▽˘)っ♨',
                    title: jobs.isEmpty
                        ? 'No downloads'
                        : _filter == 'active'
                        ? 'No active downloads'
                        : 'No finished downloads',
                    message: jobs.isEmpty ? "Start one from an anime's page." : '',
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 110), // clearance for bottom nav
                  children: [
                    if (_filter == 'all')
                      for (final (title, list) in [('In progress', active), ('History', history)]) ...[
                        if (list.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                            child: Text(
                              '$title  ·  ${list.length}',
                              style: t.textTheme.titleSmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w700),
                            ),
                          ),
                          for (final j in list) ...[_tile(context, j), const SizedBox(height: 10)],
                        ],
                      ]
                    else
                      for (final j in shown) ...[_tile(context, j), const SizedBox(height: 10)],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> j) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final aikatsu = context.aikatsu;
    final state = j['state'] as String;
    final active = activeDownloadStates.contains(state);
    final downloading = state == 'downloading' && toInt(j['total']) > 0;

    final detail = downloadStatus(j);

    final icon = switch (state) {
      'done' => Icons.play_arrow_rounded,
      'failed' => Icons.error_outline_rounded,
      'cancelled' => Icons.block_rounded,
      'queued' => Icons.schedule_rounded,
      'resolving' => Icons.travel_explore_rounded,
      'remuxing' => Icons.movie_edit,
      _ => Icons.download_rounded,
    };

    final r = BorderRadius.circular(20);

    return BouncyTap(
      borderRadius: r,
      onTap: state == 'done' ? () => _play(j) : (state == 'failed' ? () => toast('${j['error']}') : null),
      child: Container(
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: r,
          border: Border.all(
            color: state == 'done'
                ? c.primary.withValues(alpha: 0.4)
                : state == 'failed'
                ? c.error.withValues(alpha: 0.4)
                : c.outlineVariant.withValues(alpha: 0.5),
            width: 1,
          ),
          boxShadow: state == 'done' ? aikatsu.softShadow : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (state == 'done' || active)
              Positioned.fill(
                child: SakuraBackdrop(color: c.primary, secondaryColor: c.tertiary, blossomSize: 88, opacity: 0.65),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (state == 'done')
                    ScallopBadge(
                      size: 46,
                      color: c.primary,
                      child: Icon(icon, color: c.onPrimary, size: 22),
                    )
                  else
                    SquircleBadge(
                      size: 46,
                      radius: 14,
                      color: state == 'failed'
                          ? c.errorContainer
                          : state == 'cancelled'
                          ? c.surfaceContainerHighest
                          : c.secondaryContainer,
                      child: Icon(
                        icon,
                        size: 21,
                        color: state == 'failed'
                            ? c.onErrorContainer
                            : state == 'cancelled'
                            ? c.outline
                            : c.onSecondaryContainer,
                      ),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${j['title']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            PillBadge(label: 'Ep ${j['episode']}'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: state == 'failed' ? c.error : c.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: downloading ? toDouble(j['progress']) : null,
                              minHeight: 5,
                              backgroundColor: c.surfaceContainerHighest,
                              valueColor: AlwaysStoppedAnimation<Color>(aikatsu.sakuraGlow),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (downloading) ...[
                    const SizedBox(width: 10),
                    Text(
                      '${(toDouble(j['progress']) * 100).round()}%',
                      style: t.textTheme.labelMedium?.copyWith(color: c.primary, fontWeight: FontWeight.w700),
                    ),
                  ],
                  if (active) ...[
                    const SizedBox(width: 4),
                    IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => Api.get('cancelDownload', {'id': j['id']})),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
