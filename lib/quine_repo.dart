import 'dart:convert';
import 'dart:io';

/// One repo as dnf sees it, after every config file and drop-in.
class RepoInfo {
  final String id;
  final bool enabled;
  final int priority;
  final String? filePath;

  const RepoInfo({required this.id, required this.enabled, required this.priority, this.filePath});

  /// Parses `dnf repo info --all --json` (dnf5).
  static List<RepoInfo> parseDnfJson(String json) {
    final list = jsonDecode(json) as List;
    return list.cast<Map<String, dynamic>>().map((r) {
      return RepoInfo(
        id: r['id'] as String,
        enabled: r['is_enabled'] as bool? ?? false,
        priority: (r['priority'] as num?)?.toInt() ?? 99,
        filePath: r['repo_file_path'] as String?,
      );
    }).toList();
  }
}

/// Quine Linux's own RPM repo, which a `.qsi` (Quine Software Installer)
/// installs from first: it has priority over Fedora's repos, so a package
/// Quine rebuilds (qtermwidget, which qterminal pulls in) comes from there
/// rather than from Fedora. quine-linux's image ships it in
/// /etc/yum.repos.d/, but a machine on an older image, or one whose copy
/// was disabled or edited, would quietly get Fedora's build instead, so a
/// `.qsi` install checks it first and puts it back if it needs to.
///
/// packaging/quine-repo/ is a copy of quine-linux's repos/ (the .repo file
/// and the keys it names); keep the two the same.
class QuineRepo {
  static const id = 'quine-linux';
  static const priority = 10;

  /// Where layer-wizard's package installs packaging/quine-repo/.
  static const bundledDir = '/usr/share/layer-wizard/quine-repo';
  static const repoFileName = 'quine-linux.repo';
  static const keyFileNames = ['RPM-GPG-KEY-quine-packages', 'RPM-GPG-KEY-quine-forge'];

  /// What has to change for [id] to be the repo every package comes from
  /// first, given [repos] (every repo dnf knows, enabled or not).
  static QuineRepoCheck check(List<RepoInfo> repos) {
    final ours = repos.where((r) => r.id == id).firstOrNull;
    // Another enabled repo at our priority or better would tie with or beat
    // ours, and isn't ours to change.
    final rivals = repos
        .where((r) => r.id != id && r.enabled && r.priority <= priority)
        .map((r) => r.id)
        .toList();
    if (rivals.isNotEmpty) return QuineRepoCheck.outranked(rivals);
    if (ours == null) return const QuineRepoCheck.install('it isn\'t set up');
    if (!ours.enabled) return const QuineRepoCheck.install('it\'s disabled');
    if (ours.priority != priority) {
      return QuineRepoCheck.install('its priority is ${ours.priority}, not $priority');
    }
    return const QuineRepoCheck.ok();
  }

  /// Where to write the repo file: over the one that defines [id] if it's in
  /// /etc/yum.repos.d/ (so the id isn't defined twice), and otherwise as
  /// /etc/yum.repos.d/quine-linux.repo, which is where rpm-ostree reads repos
  /// from and, for dnf, overrides a same-named file under /usr.
  static String repoFileTarget(List<RepoInfo> repos) {
    final path = repos.where((r) => r.id == id).firstOrNull?.filePath;
    final name = path == null ? repoFileName : path.split('/').last;
    return '/etc/yum.repos.d/$name';
  }

  static Future<List<RepoInfo>> listRepos() async {
    final result = await Process.run('dnf', ['repo', 'info', '--all', '--json']);
    if (result.exitCode != 0) {
      final stderr = (result.stderr as String).trim();
      throw Exception(stderr.isEmpty ? 'dnf repo info failed' : stderr);
    }
    return RepoInfo.parseDnfJson(result.stdout as String);
  }

  /// Makes [id] the first repo packages come from, or explains why it
  /// can't. Returns whether the install can go ahead; [onLine] gets what it
  /// did, for the install log.
  static Future<bool> ensure(void Function(String line) onLine) async {
    final repos = await listRepos();
    final result = check(repos);
    switch (result.kind) {
      case QuineRepoCheckKind.ok:
        onLine('The "$id" repo is set up, with priority $priority.');
        return true;
      case QuineRepoCheckKind.outranked:
        onLine('The ${result.rivals.map((r) => '"$r"').join(', ')} repo(s) have priority '
            '$priority or better, so packages that Quine Linux builds itself could come '
            'from there instead of from "$id". Disable them or lower their priority '
            '(a higher number), then try again.');
        return false;
      case QuineRepoCheckKind.install:
        final target = repoFileTarget(repos);
        onLine('Setting up the "$id" repo (${result.reason}): $target…');
        final exitCode = await _install(target, onLine);
        if (exitCode != 0) {
          onLine('Couldn\'t set up the "$id" repo.');
          return false;
        }
        final after = check(await listRepos());
        if (after.kind != QuineRepoCheckKind.ok) {
          onLine('The "$id" repo still isn\'t first after setting it up: '
              '${after.reason ?? after.rivals.join(', ')}.');
          return false;
        }
        return true;
    }
  }

  /// Installs the bundled repo file at [target] and its keys in
  /// /etc/pki/rpm-gpg/, in one PolicyKit prompt.
  static Future<int> _install(String target, void Function(String line) onLine) async {
    final process = await Process.start('pkexec', [
      'sh',
      '-c',
      r'set -e; install -Dm644 "$1" "$2"; shift 2; install -Dm644 -t /etc/pki/rpm-gpg "$@"',
      'sh',
      '$bundledDir/$repoFileName',
      target,
      for (final key in keyFileNames) '$bundledDir/$key',
    ]);
    process.stdout.drain();
    process.stderr.transform(const SystemEncoding().decoder).listen((chunk) {
      for (final line in chunk.split('\n')) {
        if (line.isNotEmpty) onLine(line);
      }
    });
    return process.exitCode;
  }
}

enum QuineRepoCheckKind { ok, install, outranked }

class QuineRepoCheck {
  final QuineRepoCheckKind kind;

  /// Why it needs installing, for [QuineRepoCheckKind.install].
  final String? reason;

  /// The repos that tie with or beat ours, for [QuineRepoCheckKind.outranked].
  final List<String> rivals;

  const QuineRepoCheck.ok()
      : kind = QuineRepoCheckKind.ok,
        reason = null,
        rivals = const [];
  const QuineRepoCheck.install(String this.reason)
      : kind = QuineRepoCheckKind.install,
        rivals = const [];
  const QuineRepoCheck.outranked(this.rivals)
      : kind = QuineRepoCheckKind.outranked,
        reason = null;
}
