import 'package:flutter_test/flutter_test.dart';
import 'package:layer_wizard/recipes/recipe.dart';

void main() {
  group('parseIni', () {
    test('parses sections and key/value pairs, case-insensitively', () {
      final sections = parseIni('''
[Recipe]
Name=TeamViewer
Package=teamviewer

# a comment
; another comment

[Repo]
BaseUrl=https://example.com/
''');

      expect(sections['recipe']!['name'], 'TeamViewer');
      expect(sections['recipe']!['package'], 'teamviewer');
      expect(sections['repo']!['baseurl'], 'https://example.com/');
    });

    test('ignores lines before any section header', () {
      final sections = parseIni('Name=orphan\n[Recipe]\nPackage=x\n');
      expect(sections.containsKey('recipe'), isTrue);
      expect(sections['recipe']!.containsKey('name'), isFalse);
    });
  });

  group('Recipe.parse', () {
    test('parses a plain recipe with no repo', () {
      final recipe = Recipe.parse('calligra-words', '''
[Recipe]
Name=Calligra Words
Description=A word processor.
Package=calligra-words
''');

      expect(recipe.id, 'calligra-words');
      expect(recipe.name, 'Calligra Words');
      expect(recipe.package, 'calligra-words');
      expect(recipe.repo, isNull);
    });

    test('parses a recipe with a repo section', () {
      final recipe = Recipe.parse('teamviewer', '''
[Recipe]
Name=TeamViewer
Package=teamviewer

[Repo]
BaseUrl=https://linux.teamviewer.com/yum/stable/main/binary-\$basearch/
GpgKey=https://linux.teamviewer.com/pubkey/currentkey.asc
''');

      expect(recipe.repo, isNotNull);
      expect(recipe.repo!.id, 'teamviewer'); // defaults to the recipe id
      expect(recipe.repo!.baseUrl, contains('teamviewer.com'));
      expect(recipe.repo!.gpgCheck, isTrue); // defaults to true
    });

    test('falls back to the filename id when Name= is missing', () {
      final recipe = Recipe.parse('tailscale', '[Recipe]\nPackage=tailscale\n');
      expect(recipe.name, 'tailscale');
      expect(recipe.description, '');
    });

    test('throws when there is no [Recipe] section', () {
      expect(() => Recipe.parse('bad', '[Repo]\nBaseUrl=x\n'), throwsFormatException);
    });

    test('throws when Package= is missing', () {
      expect(() => Recipe.parse('bad', '[Recipe]\nName=Bad\n'), throwsFormatException);
    });

    test('throws when a repo section is missing BaseUrl= or GpgKey=', () {
      expect(
        () => Recipe.parse('bad', '[Recipe]\nPackage=x\n\n[Repo]\nBaseUrl=https://x/\n'),
        throwsFormatException,
      );
    });
  });

  group('RecipeRepo.toRepoFileContent', () {
    test('renders a dnf-compatible .repo file', () {
      final repo = RecipeRepo(
        id: 'teamviewer',
        name: 'TeamViewer',
        baseUrl: 'https://example.com/',
        gpgKey: 'https://example.com/key.asc',
      );

      final content = repo.toRepoFileContent();
      expect(content, contains('[teamviewer]'));
      expect(content, contains('baseurl=https://example.com/'));
      expect(content, contains('gpgcheck=1'));
      expect(content, contains('enabled=1'));
    });
  });
}
