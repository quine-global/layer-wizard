import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:layer_wizard/recipes/recipe.dart';

void main() {
  test('loadRecipeFile reads a .qsi, id from its filename', () async {
    final dir = await Directory.systemTemp.createTemp('qsi_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/qterminal.qsi')
      ..writeAsStringSync('[Recipe]\nName=QTerminal\nPackage=qterminal.x86_64\n');

    final recipe = await loadRecipeFile(file.path);

    expect(recipe.id, 'qterminal');
    expect(recipe.name, 'QTerminal');
    expect(recipe.package, 'qterminal.x86_64');
    expect(recipe.repo, isNull);
  });

  test('loadRecipeFile rejects a file with no [Recipe] section', () async {
    final dir = await Directory.systemTemp.createTemp('qsi_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/junk.qsi')..writeAsStringSync('hello\n');

    expect(loadRecipeFile(file.path), throwsFormatException);
  });
}
