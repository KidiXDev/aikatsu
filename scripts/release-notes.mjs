import { execFileSync } from 'node:child_process';

const MAX_COMMITS = 50;
const OTHER = 'Other Changes';
const SECTIONS = {
  'New Features': ['feat'],
  'Bug Fixes': ['fix'],
  Performance: ['perf'],
  Refactoring: ['refactor'],
  Documentation: ['docs'],
  Maintenance: ['build', 'ci', 'chore', 'style', 'test', 'revert'],
  [OTHER]: []
};

function git(...args) {
  return execFileSync('git', args, {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    stdio: ['ignore', 'pipe', 'pipe']
  }).trim();
}

function repositoryUrl() {
  const { GITHUB_SERVER_URL, GITHUB_REPOSITORY } = process.env;
  if (GITHUB_SERVER_URL && GITHUB_REPOSITORY)
    return `${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}`;
  const remote = git('remote', 'get-url', 'origin');
  const match = /^(?:\w+:\/\/)?(?:[^@/]+@)?([^/:]+)(?::\d+)?[/:](.+?)(?:\.git)?\/?$/u.exec(
    remote
  );
  if (!match) throw new Error(`Cannot read a repository URL from ${remote}`);
  return `https://${match[1]}/${match[2]}`;
}

function previousStableTag(tag) {
  const prefix = /^(\D*)\d/u.exec(tag)?.[1] ?? 'v';
  try {
    return git(
      'describe',
      '--tags',
      '--abbrev=0',
      `--match=${prefix}[0-9]*`,
      `--exclude=${prefix}[0-9]*.*-*`,
      `${tag}^`
    );
  } catch {
    return null;
  }
}

function categorize({ hash, subject }, repository) {
  const match = /^(\w+)(?:\(([^)]+)\))?!?:\s*(.+)$/u.exec(subject);
  const type = match?.[1].toLowerCase() ?? '';
  const section = Object.keys(SECTIONS).find((title) =>
    SECTIONS[title].includes(type)
  );
  const scope = match?.[2] ? `**${match[2]}:** ` : '';
  // Unquoted, "@types/node" would mention the GitHub user "types".
  const text = (section ? `${scope}${match[3]}` : subject).replace(
    /(?<![\w`])@[\w/-]+/gu,
    '`$&`'
  );
  const link = `[\`${hash.slice(0, 7)}\`](${repository}/commit/${hash})`;
  return { section: section ?? OTHER, line: `- ${text} (${link})` };
}

const tag = process.argv[2];
if (!tag) throw new Error('Usage: node release-notes.mjs <tag>');
git('rev-parse', '--verify', `${tag}^{commit}`);
if (git('rev-parse', '--is-shallow-repository') === 'true')
  throw new Error('Full history is needed. Check out with fetch-depth: 0');

const repository = repositoryUrl();
const previousTag = previousStableTag(tag);
const commits = git(
  'log',
  '--no-merges',
  '--format=%H %s',
  previousTag ? `${previousTag}..${tag}` : tag
)
  .split('\n')
  .filter(Boolean)
  .map((line) => {
    const [hash] = line.split(' ', 1);
    return { hash, subject: line.slice(hash.length + 1) };
  });

const entries = commits
  .slice(0, MAX_COMMITS)
  .map((commit) => categorize(commit, repository));
const sections = Object.keys(SECTIONS).flatMap((title) => {
  const lines = entries
    .filter((entry) => entry.section === title)
    .map((entry) => entry.line);
  return lines.length > 0 ? [`## ${title}\n\n${lines.join('\n')}`] : [];
});
const hidden = commits.length - entries.length;
const more = hidden > 0 ? ` (${hidden} older commits not listed)` : '';
const range = previousTag
  ? `compare/${previousTag}...${tag}`
  : `commits/${tag}`;
console.log(
  [...sections, `**Full Changelog**: ${repository}/${range}${more}`].join(
    '\n\n'
  )
);
