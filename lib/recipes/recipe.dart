import 'dart:io';

/// A ready-made install target layer-wizard can offer instead of asking the
/// user to type a package name — the thing a [Flask] is a source of.
/// Modeled on a Homebrew tap's formula: a name, the package to install, and
/// (for something not in the system's own repos, like TeamViewer) an
/// optional repo definition layer-wizard provisions first.
class Recipe {
  final String id;
  final String name;
  final String description;
  final String package;
  final RecipeRepo? repo;

  Recipe({
    required this.id,
    required this.name,
    required this.description,
    required this.package,
    this.repo,
  });

  /// Parses one `.recipe` file's contents. The format mirrors flatpak's own
  /// `.preinstall` files (see `man flatpak-preinstall`) and systemd unit
  /// files: `[Section]` headers, `Key=Value` lines, `#`/`;`-prefixed
  /// comments. [id] is the filename stem (e.g. "teamviewer.recipe" ->
  /// "teamviewer"), not read from the file itself — a flask's recipes are
  /// namespaced by their filenames the same way the flask is namespaced by
  /// its own directory.
  factory Recipe.parse(String id, String contents) {
    final sections = parseIni(contents);
    final recipeSection = sections['recipe'];
    if (recipeSection == null) {
      throw FormatException('$id.recipe has no [Recipe] section');
    }
    final package = recipeSection['package'];
    if (package == null || package.isEmpty) {
      throw FormatException('$id.recipe is missing Package=');
    }

    final repoSection = sections['repo'];
    final repo = repoSection == null ? null : RecipeRepo.fromIni(id, repoSection);

    return Recipe(
      id: id,
      name: recipeSection['name'] ?? id,
      description: recipeSection['description'] ?? '',
      package: package,
      repo: repo,
    );
  }
}

/// Reads a recipe from a standalone file — a `.qsi` (Quine Software
/// Installer) the user double-clicked, or any `.recipe`. Same format as a
/// flask's recipes; the id is the filename minus its extension.
Future<Recipe> loadRecipeFile(String path) async {
  final fileName = path.split('/').last;
  final dot = fileName.lastIndexOf('.');
  final id = dot > 0 ? fileName.substring(0, dot) : fileName;
  return Recipe.parse(id, await File(path).readAsString());
}

/// A vendor repo a [Recipe] needs enabled before its package will resolve —
/// e.g. TeamViewer, which Fedora's own repos don't carry. Provisioned via
/// `OstreeService.provisionRepo` right before the install itself, so the
/// recipe is self-contained: it works on any rpm-ostree system running
/// layer-wizard, not just one that happens to already have the repo.
class RecipeRepo {
  final String id;
  final String name;
  final String baseUrl;
  final String gpgKey;
  final bool gpgCheck;
  final bool repoGpgCheck;

  RecipeRepo({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.gpgKey,
    this.gpgCheck = true,
    this.repoGpgCheck = true,
  });

  factory RecipeRepo.fromIni(String recipeId, Map<String, String> section) {
    final baseUrl = section['baseurl'];
    final gpgKey = section['gpgkey'];
    if (baseUrl == null || gpgKey == null) {
      throw FormatException(
        '$recipeId.recipe\'s [Repo] section needs BaseUrl= and GpgKey=',
      );
    }
    return RecipeRepo(
      id: section['id'] ?? recipeId,
      name: section['name'] ?? recipeId,
      baseUrl: baseUrl,
      gpgKey: gpgKey,
      gpgCheck: section['gpgcheck'] != 'false',
      repoGpgCheck: section['repogpgcheck'] != 'false',
    );
  }

  /// Renders this as a `.repo` file in dnf/yum's own format, ready to write
  /// to `/etc/yum.repos.d/$id.repo`.
  String toRepoFileContent() => '''
[$id]
name=$name
baseurl=$baseUrl
gpgkey=$gpgKey
gpgcheck=${gpgCheck ? 1 : 0}
repo_gpgcheck=${repoGpgCheck ? 1 : 0}
enabled=1
type=rpm-md
''';
}

/// Parses `[Section]` / `Key=Value` text into section name -> (lowercased
/// key -> value), matching systemd unit file / `.desktop` file conventions.
/// Blank lines and lines starting with `#` or `;` are ignored. Section
/// names are lowercased too, so `[Recipe]` and `[recipe]` are the same
/// section.
Map<String, Map<String, String>> parseIni(String contents) {
  final sections = <String, Map<String, String>>{};
  String? current;
  for (final rawLine in contents.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      current = line.substring(1, line.length - 1).trim().toLowerCase();
      sections.putIfAbsent(current, () => {});
      continue;
    }
    final eq = line.indexOf('=');
    if (eq == -1 || current == null) continue;
    final key = line.substring(0, eq).trim().toLowerCase();
    final value = line.substring(eq + 1).trim();
    sections[current]![key] = value;
  }
  return sections;
}
