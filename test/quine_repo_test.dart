import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:layer_wizard/quine_repo.dart';

RepoInfo repo(String id, {bool enabled = true, int priority = 99, String? file}) =>
    RepoInfo(id: id, enabled: enabled, priority: priority, filePath: file);

void main() {
  final fedora = [repo('fedora'), repo('updates'), repo('copr:x', enabled: false, priority: 1)];

  group('QuineRepo.check', () {
    test('ok when quine-linux is enabled at priority 10 and nothing beats it', () {
      final result = QuineRepo.check([...fedora, repo('quine-linux', priority: 10)]);
      expect(result.kind, QuineRepoCheckKind.ok);
    });

    test('installs it when it is missing (an image from before the repo)', () {
      final result = QuineRepo.check(fedora);
      expect(result.kind, QuineRepoCheckKind.install);
      expect(result.reason, contains('isn\'t set up'));
    });

    test('installs it when it is disabled', () {
      final result = QuineRepo.check([...fedora, repo('quine-linux', enabled: false, priority: 10)]);
      expect(result.kind, QuineRepoCheckKind.install);
      expect(result.reason, contains('disabled'));
    });

    test('installs it when its priority was changed', () {
      final result = QuineRepo.check([...fedora, repo('quine-linux', priority: 99)]);
      expect(result.kind, QuineRepoCheckKind.install);
      expect(result.reason, contains('99'));
    });

    test('an enabled repo at priority 10 or better outranks it; disabled ones do not', () {
      final result = QuineRepo.check([
        ...fedora,
        repo('quine-linux', priority: 10),
        repo('tie', priority: 10),
        repo('better', priority: 5),
      ]);
      expect(result.kind, QuineRepoCheckKind.outranked);
      expect(result.rivals, ['tie', 'better']);
    });
  });

  group('QuineRepo.repoFileTarget', () {
    test('quine-linux.repo in /etc/yum.repos.d/ when it is not defined', () {
      expect(QuineRepo.repoFileTarget(fedora), '/etc/yum.repos.d/quine-linux.repo');
    });

    test('over the file that already defines it, so the id is not defined twice', () {
      expect(
        QuineRepo.repoFileTarget([repo('quine-linux', file: '/etc/yum.repos.d/quine.repo')]),
        '/etc/yum.repos.d/quine.repo',
      );
      expect(
        QuineRepo.repoFileTarget([repo('quine-linux', file: '/usr/share/dnf5/repos.d/quine-linux.repo')]),
        '/etc/yum.repos.d/quine-linux.repo',
      );
    });
  });

  test('RepoInfo.parseDnfJson reads dnf5 repo info', () {
    final repos = RepoInfo.parseDnfJson('''
[{"id":"fedora","is_enabled":true,"priority":99,"repo_file_path":"/usr/share/dnf5/repos.d/fedora.repo"},
 {"id":"quine-linux","is_enabled":false,"priority":10,"repo_file_path":"/etc/yum.repos.d/quine-linux.repo"}]
''');
    expect(repos.map((r) => r.id), ['fedora', 'quine-linux']);
    expect(repos[1].enabled, isFalse);
    expect(repos[1].priority, 10);
    expect(repos[1].filePath, '/etc/yum.repos.d/quine-linux.repo');
  });

  test('the bundled repo file is quine-linux at priority 10, with the keys it names', () {
    final contents = File('packaging/quine-repo/${QuineRepo.repoFileName}').readAsStringSync();
    expect(contents, contains('[${QuineRepo.id}]'));
    expect(contents, contains('\npriority=${QuineRepo.priority}\n'));
    for (final key in QuineRepo.keyFileNames) {
      expect(contents, contains('file:///etc/pki/rpm-gpg/$key'));
      expect(File('packaging/quine-repo/$key').existsSync(), isTrue, reason: key);
    }
  });
}
