import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final importPattern = RegExp(
    r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );

  List<File> dartFilesIn(String dirPath) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      return const <File>[];
    }
    return dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList(growable: false);
  }

  group('PieceLearning architecture boundaries', () {
    test('domain/ is pure Dart with zero UI, Riverpod, sqflite, or feature imports', () {
      final files = dartFilesIn('lib/features/piece_learning/domain');
      expect(files, isNotEmpty);

      const forbiddenPrefixes = <String>[
        'package:flutter/',
        'package:material_ui/',
        'package:flutter_riverpod/',
        'package:smufl_notation/',
        'package:sqflite/',
        'package:piano_exercises/features/catalog/',
        'package:piano_exercises/features/midi/',
        'package:piano_exercises/features/piece_practice/',
        'package:piano_exercises/features/score_playback/',
        'package:piano_exercises/features/piece_learning/state/',
        'package:piano_exercises/features/piece_learning/ui/',
        'package:piano_exercises/features/piece_learning/data/',
        'dart:io',
        'dart:ui',
      ];

      for (final file in files) {
        final content = file.readAsStringSync();
        for (final match in importPattern.allMatches(content)) {
          final uri = match.group(1)!;
          for (final forbidden in forbiddenPrefixes) {
            expect(
              uri.startsWith(forbidden),
              isFalse,
              reason: '${file.path} has forbidden directive "$uri".',
            );
          }
        }
      }
    });

    test('state/ imports zero ui/data/material_ui and uses cross-feature barrels only', () {
      final files = dartFilesIn('lib/features/piece_learning/state');
      expect(files, isNotEmpty);

      for (final file in files) {
        final content = file.readAsStringSync();
        for (final match in importPattern.allMatches(content)) {
          final uri = match.group(1)!;
          expect(
            uri.contains('/features/piece_learning/ui/') ||
                uri.contains('/features/piece_learning/data/') ||
                uri.startsWith('package:material_ui/') ||
                uri.startsWith('package:flutter/'),
            isFalse,
            reason: '${file.path} has forbidden directive "$uri".',
          );
          _expectBarrelOnly(file.path, uri);
        }
      }
    });

    test('ui/ uses package:material_ui and barrel-only cross-feature imports', () {
      final uiFiles = dartFilesIn('lib/features/piece_learning/ui');
      expect(uiFiles, isNotEmpty);

      for (final file in uiFiles) {
        final content = file.readAsStringSync();
        expect(
          content.contains('package:flutter/material.dart'),
          isFalse,
          reason:
              '${file.path} must import package:material_ui/material_ui.dart.',
        );
        for (final match in importPattern.allMatches(content)) {
          _expectBarrelOnly(file.path, match.group(1)!);
        }
      }
    });

    test(
      'lower features and shared/ never import piece_learning (zero cycles)',
      () {
        for (final dir in const <String>[
          'lib/shared',
          'lib/features/catalog',
          'lib/features/midi',
          'lib/features/score_playback',
          'lib/features/piece_practice',
          'lib/features/drill',
          'lib/features/progression',
          'lib/features/score_editor',
        ]) {
          for (final file in dartFilesIn(dir)) {
            expect(
              file.readAsStringSync().contains('piece_learning'),
              isFalse,
              reason: '${file.path} must never import piece_learning.',
            );
          }
        }
      },
    );
  });
}

void _expectBarrelOnly(String filePath, String uri) {
  const barrels = <String, String>{
    '/features/catalog/':
        'package:piano_exercises/features/catalog/catalog.dart',
    '/features/midi/': 'package:piano_exercises/features/midi/midi.dart',
    '/features/piece_practice/':
        'package:piano_exercises/features/piece_practice/piece_practice.dart',
    '/features/score_playback/':
        'package:piano_exercises/features/score_playback/score_playback.dart',
  };
  for (final entry in barrels.entries) {
    if (uri.contains(entry.key)) {
      expect(
        uri,
        entry.value,
        reason: '$filePath must import ${entry.value} barrel only (got $uri).',
      );
    }
  }
}
