import 'recipe.dart';

/// A named source of [Recipe]s — either "core" (bundled with layer-wizard
/// itself) or a tap someone added by URL: a git repo of `.recipe` files,
/// cloned locally. Modeled directly on a Homebrew tap: ready-made recipes
/// come from core, and anyone can provision their own by adding a flask.
class Flask {
  final String name;
  final String? url; // null for the bundled core flask
  final List<Recipe> recipes;

  Flask({required this.name, this.url, required this.recipes});

  bool get isCore => url == null;
}
