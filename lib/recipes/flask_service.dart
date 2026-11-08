import 'dart:convert';
import 'dart:io';

import 'flask.dart';
import 'recipe.dart';

/// Discovers and manages [Flask]s: the bundled "core" set of recipes
/// shipped with layer-wizard's own RPM, plus any the user has added by
/// URL — git repos of `.recipe` files, cloned locally, the same shape a
/// Homebrew tap has for formulae.
class FlaskService {
  static final FlaskService instance = FlaskService._();
  FlaskService._();

  /// Where layer-wizard's own package installs the bundled recipes (see
  /// packaging/layer-wizard.spec).
  static const corePath = '/usr/share/layer-wizard/recipes';

  static String get _flasksDir =>
      '${Platform.environment['HOME']}/.local/share/layer_wizard/flasks';
  static String get _manifestPath => '$_flasksDir.json';

  /// All flasks, core first, in the order the rest were added.
  Future<List<Flask>> listFlasks() async {
    final flasks = <Flask>[
      Flask(name: 'core', recipes: await _recipesIn(corePath)),
    ];
    for (final entry in await _readManifest()) {
      final name = entry['name']!;
      flasks.add(Flask(
        name: name,
        url: entry['url'],
        recipes: await _recipesIn('$_flasksDir/$name'),
      ));
    }
    return flasks;
  }

  /// Clones [url] into a new flask directory and records it in the
  /// manifest. [name] defaults to the repo's basename (minus `.git`).
  Future<Flask> addFlask(String url, {String? name}) async {
    final flaskName = name ?? _nameFromUrl(url);
    if (flaskName == 'core') {
      throw Exception('"core" is reserved for layer-wizard\'s own recipes.');
    }
    final dir = Directory(_flasksDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    final dest = '$_flasksDir/$flaskName';
    if (await Directory(dest).exists()) {
      throw Exception('A flask named "$flaskName" is already added.');
    }

    final result = await Process.run('git', ['clone', '--depth=1', url, dest]);
    if (result.exitCode != 0) {
      final stderr = (result.stderr as String).trim();
      throw Exception(stderr.isEmpty ? 'git clone failed.' : stderr);
    }

    final manifest = await _readManifest();
    manifest.add({'name': flaskName, 'url': url});
    await _writeManifest(manifest);
    return Flask(name: flaskName, url: url, recipes: await _recipesIn(dest));
  }

  /// Removes a previously-added flask: its clone and its manifest entry.
  /// A no-op for the core flask, which isn't something this manages.
  Future<void> removeFlask(String name) async {
    if (name == 'core') return;
    final manifest = await _readManifest();
    manifest.removeWhere((e) => e['name'] == name);
    await _writeManifest(manifest);
    final dir = Directory('$_flasksDir/$name');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<List<Map<String, String>>> _readManifest() async {
    final file = File(_manifestPath);
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as List;
      return data
          .cast<Map<String, dynamic>>()
          .map((e) => e.map((k, v) => MapEntry(k, v as String)))
          .toList();
    } catch (_) {
      // Corrupt manifest — treat as "no flasks added" rather than crashing
      // flask discovery; core recipes still work either way.
      return [];
    }
  }

  Future<void> _writeManifest(List<Map<String, String>> manifest) async {
    final dir = Directory(_flasksDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    await File(_manifestPath).writeAsString(jsonEncode(manifest));
  }

  /// `.recipe` files directly inside [path] (non-recursive — a flask is
  /// just a flat directory of them), parsed by filename stem. A file that
  /// fails to parse is skipped rather than losing every other recipe in
  /// the same flask over one bad one.
  Future<List<Recipe>> _recipesIn(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) return [];
    final recipes = <Recipe>[];
    for (final entity in dir.listSync()) {
      if (entity is! File || !entity.path.endsWith('.recipe')) continue;
      final fileName = entity.uri.pathSegments.last;
      final id = fileName.substring(0, fileName.length - '.recipe'.length);
      try {
        recipes.add(Recipe.parse(id, await entity.readAsString()));
      } catch (_) {
        continue;
      }
    }
    recipes.sort((a, b) => a.name.compareTo(b.name));
    return recipes;
  }

  String _nameFromUrl(String url) {
    var stem = url.split('/').last;
    if (stem.endsWith('.git')) stem = stem.substring(0, stem.length - 4);
    return stem.isEmpty ? 'flask' : stem;
  }
}
