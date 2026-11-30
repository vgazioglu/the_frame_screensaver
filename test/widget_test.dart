import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_frame_screensaver/core/models/artwork.dart';
import 'package:the_frame_screensaver/core/models/frame_settings.dart';
import 'package:the_frame_screensaver/data/artwork_repository.dart';
import 'package:the_frame_screensaver/main.dart';
import 'package:the_frame_screensaver/presentation/controllers/screensaver_controller.dart';
import 'package:the_frame_screensaver/presentation/widgets/frame_canvas.dart';
import 'package:the_frame_screensaver/presentation/widgets/museum_plaque.dart';

void main() {
  testWidgets('TheFrameApp mounts cleanly', (WidgetTester tester) async {
    final controller = ScreensaverController();
    await tester.pumpWidget(TheFrameApp(
      controller: controller,
      isScreensaverMode: false,
    ));

    expect(find.byType(TheFrameApp), findsOneWidget);
  });

  test('ScreensaverController cycles through Samsung modes with toggleFitMode', () {
    final controller = ScreensaverController();
    expect(controller.settings.fitMode, ArtworkFitMode.samsungNoMat);

    controller.toggleFitMode();
    expect(controller.settings.fitMode, ArtworkFitMode.smartMat);

    controller.toggleFitMode();
    expect(controller.settings.fitMode, ArtworkFitMode.samsungNoMat);
  });

  testWidgets('FrameCanvas in Samsung mode displays edge-to-edge with BoxFit.cover and no plaque or bezel', (WidgetTester tester) async {
    const artwork = Artwork(
      id: 'test-art',
      title: 'Starry Night',
      artist: 'Van Gogh',
      year: '1889',
      medium: 'Oil on canvas',
      museum: 'MoMA',
      assetPath: 'assets/paintings/van_gogh_cypresses.jpg',
    );

    const settings = FrameSettings(
      fitMode: ArtworkFitMode.samsungNoMat,
      showMuseumPlaque: false,
      bezelStyle: FrameBezelStyle.none,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FrameCanvas(
            artwork: artwork,
            settings: settings,
          ),
        ),
      ),
    );

    // In Samsung mode:
    // 1. Plaque MUST NOT be rendered
    expect(find.byType(MuseumPlaque), findsNothing);

    // 2. Image widget has BoxFit.cover (Aspect ratio MUST be preserved, never fill!)
    final imageFinder = find.byType(Image);
    expect(imageFinder, findsOneWidget);
    final imageWidget = tester.widget<Image>(imageFinder);
    expect(imageWidget.fit, BoxFit.cover);
  });

  test('ScreensaverController does not repeat artworks in the same session', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_session_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      final controller = ScreensaverController(repository: repo);
      await controller.initialize();

      final shownIds = <String>{};
      shownIds.add(controller.currentArtwork.id);

      final totalToAdvance = controller.artworks.length - 1;
      for (int i = 0; i < totalToAdvance; i++) {
        controller.nextArtwork();
        expect(shownIds.contains(controller.currentArtwork.id), isFalse);
        shownIds.add(controller.currentArtwork.id);
      }
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository.slugify generates clean human-readable filenames and transliterates diacritics', () {
    final slug1 = ArtworkRepository.slugify('Vincent van Gogh - Wheat Field');
    expect(slug1, 'vincent_van_gogh_wheat_field');
    expect(slug1.startsWith('met'), isFalse);

    final slug2 = ArtworkRepository.slugify('Claude Monet - Cliff Walk at Pourville');
    expect(slug2, 'claude_monet_cliff_walk_at_pourville');
    expect(slug2.startsWith('met'), isFalse);

    // Diakritik harf testi (harf düşmesi engellenmeli)
    final slug3 = ArtworkRepository.slugify('Édouard Vuillard - Café Wepler');
    expect(slug3, 'edouard_vuillard_cafe_wepler');

    final slug4 = ArtworkRepository.slugify('Georges Seurat - Study for "Bathers at Asnières"');
    expect(slug4, 'georges_seurat_study_for_bathers_at_asnieres');

    final slug5 = ArtworkRepository.slugify('Juan van der Hamen y Léon - Still Life with Sweets');
    expect(slug5, 'juan_van_der_hamen_y_leon_still_life_with_sweets');
  });

  test('ArtworkRepository.isViolentOrInappropriate filters gruesome and violent themes', () {
    expect(ArtworkRepository.isViolentOrInappropriate("Perseus's Last Duty"), isTrue);
    expect(ArtworkRepository.isViolentOrInappropriate("The Raft of the Medusa"), isTrue);
    expect(ArtworkRepository.isViolentOrInappropriate("The Christian Martyr's Last Prayer"), isTrue);
    expect(ArtworkRepository.isViolentOrInappropriate("The Suicide of Saul"), isTrue);
    expect(ArtworkRepository.isViolentOrInappropriate("Brothel Scene"), isTrue);
    expect(ArtworkRepository.isViolentOrInappropriate("The Starry Night"), isFalse);
    expect(ArtworkRepository.isViolentOrInappropriate("Among the Sierra Nevada, California"), isFalse);
    expect(ArtworkRepository.isViolentOrInappropriate("The Birth of Venus"), isFalse);
    expect(ArtworkRepository.isViolentOrInappropriate("Olympia"), isFalse);
    expect(ArtworkRepository.isViolentOrInappropriate("La maja desnuda"), isFalse);
    expect(ArtworkRepository.isViolentOrInappropriate("Reclining Nude"), isFalse);
  });

  test('FrameSettings serializes and deserializes timeout and cycle settings accurately', () {
    const original = FrameSettings(
      matteDimmingFactor: 0.72,
      enableAmbientDimming: true,
      autoCycleSeconds: 180,
      idleTimeoutMinutes: 15,
      fitMode: ArtworkFitMode.samsungNoMat,
      enableCanvasTexture: true,
    );

    final json = original.toJson();
    expect(json['matteDimmingFactor'], 0.72);
    expect(json['autoCycleSeconds'], 180);
    expect(json['idleTimeoutMinutes'], 15);
    expect(json['enableAmbientDimming'], true);

    final recovered = FrameSettings.fromJson(json);
    expect(recovered.matteDimmingFactor, 0.72);
    expect(recovered.autoCycleSeconds, 180);
    expect(recovered.idleTimeoutMinutes, 15);
    expect(recovered.enableAmbientDimming, true);
    expect(recovered.fitMode, ArtworkFitMode.samsungNoMat);
  });

  test('FrameSettings defaults and validates the screensaver idle timeout', () {
    expect(const FrameSettings().idleTimeoutMinutes, 3);
    expect(
      FrameSettings.fromJson({'idleTimeoutMinutes': 4}).idleTimeoutMinutes,
      3,
    );
    expect(
      FrameSettings.fromJson({'idleTimeoutMinutes': 60}).idleTimeoutMinutes,
      60,
    );
  });

  test('ArtworkRepository saves, loads, and clears shown history to disk', () async {
    final tempDir = Directory.systemTemp.createTempSync('repo_test_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      expect(await repo.loadShownHistory(), isEmpty);

      await repo.saveShownHistory(['art-1', 'art-2', 'art-3']);
      final loaded = await repo.loadShownHistory();
      expect(loaded, ['art-1', 'art-2', 'art-3']);

      await repo.clearShownHistory();
      expect(await repo.loadShownHistory(), isEmpty);
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ScreensaverController remembers shown artworks across sessions via disk', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_history_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      final controller1 = ScreensaverController(repository: repo);
      await controller1.initialize();

      final firstShownId = controller1.currentArtwork.id;
      expect(controller1.shownArtworkIds.contains(firstShownId), isTrue);

      // Diskteki geçmişi doğrula
      final savedHistory = await repo.loadShownHistory();
      expect(savedHistory.contains(firstShownId), isTrue);

      // Yeni bir oturum başlatıldığında daha önce gösterilen eser tekrar ilk olarak seçilmemeli (alternatif varsa)
      final controller2 = ScreensaverController(repository: repo);
      await controller2.initialize();

      if (controller2.artworks.length > 1) {
        expect(controller2.currentArtwork.id, isNot(firstShownId));
      }
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ScreensaverController resets history when maxHistoryCapacity is reached to prevent file bloat', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_cap_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      // Kapasiteyi küçük tutarak (ör. 3) sıfırlama mekanizmasını test et
      final controller = ScreensaverController(
        repository: repo,
        maxHistoryCapacity: 3,
      );
      await controller.initialize();

      // İlerleterek geçmişi doldur
      controller.nextArtwork();
      controller.nextArtwork();
      controller.nextArtwork();

      // maxHistoryCapacity aşıldığında dosya sonsuza kadar büyümemeli, sıfırlanmalı
      expect(controller.shownArtworkIds.length, lessThanOrEqualTo(3));
      final savedHistory = await repo.loadShownHistory();
      expect(savedHistory.length, lessThanOrEqualTo(3));
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ScreensaverController resets history when all artworks are shown without back-to-back repetition', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_cycle_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      final controller = ScreensaverController(repository: repo);
      await controller.initialize();

      final total = controller.artworks.length;
      final firstRoundIds = <String>{controller.currentArtwork.id};

      for (int i = 0; i < total - 1; i++) {
        controller.nextArtwork();
        firstRoundIds.add(controller.currentArtwork.id);
      }

      // Tüm eserler ilk turda gösterildi
      expect(firstRoundIds.length, total);

      final lastIdBeforeReset = controller.currentArtwork.id;
      // Bir sonraki geçiş döngüyü sıfırlayarak yeni bir eser seçmeli
      controller.nextArtwork();

      if (total > 1) {
        // Sıfırlama sonrasında hemen bir önceki eser peş peşe tekrarlanmamalı
        expect(controller.currentArtwork.id, isNot(lastIdBeforeReset));
      }
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository auto-registers uncataloged archive paintings into rotation', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_manual_');
    try {
      final paintingsDir = Directory('${tempDir.path}/paintings')..createSync(recursive: true);
      // 1600x900 PNG header (> 50KB padding)
      final manualFile = File('${paintingsDir.path}/manual_test_painting.png');
      final bytes = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
        0x00, 0x00, 0x00, 0x0D, // IHDR length
        0x49, 0x48, 0x44, 0x52, // IHDR
        0x00, 0x00, 0x06, 0x40, // width = 1600
        0x00, 0x00, 0x03, 0x84, // height = 900
        ...List.filled(55000, 0),
      ];
      manualFile.writeAsBytesSync(bytes);

      final repo = ArtworkRepository(cacheDir: tempDir);
      final controller = ScreensaverController(repository: repo);
      await controller.initialize();

      expect(
        controller.artworks.any((a) => a.id == 'local-manual_test_painting'),
        isTrue,
      );

      final visited = <String>{controller.currentArtwork.id};
      for (int i = 0; i < controller.artworks.length - 1; i++) {
        controller.nextArtwork();
        visited.add(controller.currentArtwork.id);
      }
      expect(visited.contains('local-manual_test_painting'), isTrue);
      expect(visited.length, controller.artworks.length);
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ScreensaverController.initialize does not repeat the last shown artwork when starting a new cycle', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_wrap_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      final allIds = ArtworkRepository.bundledMasterpieces.map((a) => a.id).toList();
      expect(allIds.length, greaterThanOrEqualTo(2));

      // Tüm eserler daha önce gösterilmiş; en son gösterilen allIds.last
      await repo.saveShownHistory(allIds);

      for (int run = 0; run < 10; run++) {
        await repo.saveShownHistory(allIds);
        final controller = ScreensaverController(repository: repo);
        await controller.initialize();
        expect(controller.currentArtwork.id, isNot(allIds.last));
      }
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ScreensaverController evicts oldest history via FIFO instead of wiping all history', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_fifo_');
    try {
      final paintingsDir = Directory('${tempDir.path}/paintings')
        ..createSync(recursive: true);
      for (final name in const ['old_1.png', 'old_2.png', 'recent_3.png']) {
        _writeTestLandscapePng(File('${paintingsDir.path}/$name'));
      }

      final repo = ArtworkRepository(cacheDir: tempDir);
      await repo.saveShownHistory([
        'local-old_1',
        'local-old_2',
        'local-recent_3',
      ]);

      final controller = ScreensaverController(
        repository: repo,
        maxHistoryCapacity: 3,
      );
      await controller.initialize();

      // Kapasite 3: en eski 'local-old_1' çıkarılmalı, 'local-old_2', 'local-recent_3' ve yeni gösterilen kalmalı
      expect(controller.shownArtworkIds.length, 3);
      expect(controller.shownArtworkIds.contains('local-old_1'), isFalse);
      expect(controller.shownArtworkIds.contains('local-old_2'), isTrue);
      expect(controller.shownArtworkIds.contains('local-recent_3'), isTrue);
      expect(controller.shownArtworkIds.contains(controller.currentArtwork.id), isTrue);
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository.saveShownHistory handles rapid concurrent writes without corruption', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_conc_');
    try {
      final repo = ArtworkRepository(cacheDir: tempDir);
      await Future.wait([
        repo.saveShownHistory(['a']),
        repo.saveShownHistory(['a', 'b']),
        repo.saveShownHistory(['a', 'b', 'c']),
        repo.saveShownHistory(['a', 'b', 'c', 'd']),
      ]);

      final loaded = await repo.loadShownHistory();
      expect(loaded, ['a', 'b', 'c', 'd']);
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository.saveArtworkToCatalog preserves real metadata without creating a local- duplicate', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_save_meta_');
    try {
      final paintingsDir = Directory('${tempDir.path}/paintings')
        ..createSync(recursive: true);
      final file = File('${paintingsDir.path}/claude_monet_water_lilies.png');
      _writeTestLandscapePng(file);

      final repo = ArtworkRepository(cacheDir: tempDir);
      await repo.saveArtworkToCatalog(
        Artwork(
          id: 'claude_monet_water_lilies',
          title: 'Water Lilies',
          artist: 'Claude Monet',
          year: '1906',
          medium: 'Oil on canvas',
          museum: 'Art Institute of Chicago',
          localFilePath: file.path,
        ),
      );

      final loaded = await repo.loadAllArtworks();
      final matches = loaded.where((a) => a.localFilePath == file.path).toList();
      expect(matches.length, 1);
      expect(matches.first.id, 'claude_monet_water_lilies');
      expect(matches.first.artist, 'Claude Monet');
      expect(
        loaded.any((a) => a.id == 'local-claude_monet_water_lilies'),
        isFalse,
      );

      final catalogFile = File('${tempDir.path}/catalog.json');
      final catalogEntries =
          (jsonDecode(catalogFile.readAsStringSync()) as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(
        catalogEntries.where((e) => e['localFilePath'] == file.path).length,
        1,
      );
      expect(
        catalogEntries.any((e) => e['id'] == 'local-claude_monet_water_lilies'),
        isFalse,
      );
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository.loadAllArtworks heals duplicate catalog entries by preferring real metadata over local- placeholder', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_heal_');
    try {
      final paintingsDir = Directory('${tempDir.path}/paintings')
        ..createSync(recursive: true);
      final file =
          File('${paintingsDir.path}/henry_lee_mcfee_fruits_and_flowers.png');
      _writeTestLandscapePng(file);

      final catalogFile = File('${tempDir.path}/catalog.json');
      catalogFile.writeAsStringSync(
        jsonEncode([
          {
            'id': 'local-henry_lee_mcfee_fruits_and_flowers',
            'title': 'Henry Lee Mcfee Fruits And Flowers',
            'artist': 'Archive Collection',
            'year': '',
            'medium': 'Oil on canvas',
            'museum': 'Local Archive',
            'localFilePath': file.path,
          },
          {
            'id': 'henry_lee_mcfee_fruits_and_flowers',
            'title': 'Fruits and Flowers',
            'artist': 'Henry Lee McFee',
            'year': '1927',
            'medium': 'oil on canvas',
            'museum': 'The Cleveland Museum of Art',
            'localFilePath': file.path,
            'remoteImageUrl':
                'https://openaccess-cdn.clevelandart.org/1928.258/1928.258_print.jpg',
          },
        ]),
      );

      final repo = ArtworkRepository(cacheDir: tempDir);
      final loaded = await repo.loadAllArtworks();
      final matches = loaded.where((a) => a.localFilePath == file.path).toList();
      expect(matches.length, 1);
      expect(matches.first.id, 'henry_lee_mcfee_fruits_and_flowers');
      expect(matches.first.artist, 'Henry Lee McFee');
      expect(
        loaded.any((a) => a.id == 'local-henry_lee_mcfee_fruits_and_flowers'),
        isFalse,
      );

      final healedCatalog =
          (jsonDecode(catalogFile.readAsStringSync()) as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(
        healedCatalog.where((e) => e['localFilePath'] == file.path).length,
        1,
      );
      expect(
        healedCatalog.firstWhere(
          (e) => e['localFilePath'] == file.path,
        )['id'],
        'henry_lee_mcfee_fruits_and_flowers',
      );
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository.sanitizeMetadataText and sanitizeArtistName clean HTML, QS markers, and life dates', () {
    expect(
      ArtworkRepository.sanitizeMetadataText(
        '<div class="fn"><div style="display:none">hidden</div><i>Winter &amp; Snow</i></div>title QS:P1476,en:"Winter"',
      ),
      'Winter & Snow',
    );
    expect(
      ArtworkRepository.sanitizeMetadataText(
        '1841&nbsp;<span class="mw-valign-text-top noprint"><a href="#">Edit this at Wikidata</a></span>date QS:P571,+1841-00',
      ),
      '1841',
    );
    expect(
      ArtworkRepository.sanitizeMetadataText(
        'Plato&#39;s Symposium &mdash; Study &quot;A&quot;',
      ),
      'Plato\'s Symposium — Study "A"',
    );
    expect(
      ArtworkRepository.sanitizeArtistName(
        '<bdi><a href="https://en.wikipedia.org">Conrad Martens</a> (1801 - 1878) &ndash; artist (British)</bdi>',
      ),
      'Conrad Martens',
    );
    expect(
      ArtworkRepository.sanitizeArtistName(
        'Vilhelms Purvītis (1872 - 1945) – Creator Details',
      ),
      'Vilhelms Purvītis',
    );
  });

  test('ScreensaverController never triggers automatic online downloads during initialize or artwork cycling', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_no_auto_');
    ScreensaverController? controller;
    try {
      final repo = _TrackingArtworkRepository(cacheDir: tempDir);
      controller = ScreensaverController(repository: repo);
      await controller.initialize();

      for (int i = 0; i < 5; i++) {
        controller.nextArtwork();
      }
      await Future<void>.delayed(Duration.zero);

      expect(repo.fetchCallCount, 0);
      expect(controller.isFetchingOnline, isFalse);
    } finally {
      controller?.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ArtworkRepository.classicalMuseumCollections defines all 10 Samsung-style classical museums and builds valid SPARQL queries', () {
    const collections = ArtworkRepository.classicalMuseumCollections;
    expect(collections.length, 10);
    expect(collections.map((c) => c.qid).toSet().length, 10);

    final joinedNames = collections.map((c) => c.name).join(' | ');
    for (final expected in const [
      'Louvre',
      'Prado',
      'Kunsthistorisches Museum',
      'Uffizi',
      'Rijksmuseum',
      'National Gallery',
      "Musée d'Orsay",
      'MUNCH Museum',
      'Van Gogh Museum',
      'Belvedere',
    ]) {
      expect(joinedNames, contains(expected));
    }

    final louvre = collections.firstWhere((c) => c.qid == 'Q3044768');
    final louvreQuery = ArtworkRepository.buildWikidataMuseumQuery(louvre);
    expect(louvreQuery, contains('wd:Q3044768'));
    expect(louvreQuery, contains('1.45'));
    expect(louvreQuery, contains('2.10'));
    expect(louvreQuery, contains('YEAR(?death) <= 1954'));
    expect(louvreQuery, isNot(contains('ORDER BY')));

    final munch = collections.firstWhere((c) => c.qid == 'Q844926');
    final munchQuery = ArtworkRepository.buildWikidataMuseumQuery(munch);
    expect(munchQuery, contains('wd:Q41406'));
    expect(munchQuery, contains('wd:Q844926'));
  });

  test('ArtworkRepository.normalizeWikimediaFilePathUrl upgrades to HTTPS and adds width parameter', () {
    expect(
      ArtworkRepository.normalizeWikimediaFilePathUrl(
        'http://commons.wikimedia.org/wiki/Special:FilePath/Foo.jpg',
      ),
      'https://commons.wikimedia.org/wiki/Special:FilePath/Foo.jpg?width=2560',
    );
    expect(
      ArtworkRepository.normalizeWikimediaFilePathUrl(
        'https://commons.wikimedia.org/wiki/Special:FilePath/Foo.jpg?width=3840',
      ),
      'https://commons.wikimedia.org/wiki/Special:FilePath/Foo.jpg?width=3840',
    );
  });

  test('ArtworkRepository.buildWikidataNudeQuery targets public-domain widescreen nude oil paintings', () {
    final query = ArtworkRepository.buildWikidataNudeQuery();
    expect(query, contains('wd:Q40446'));
    expect(query, contains('wd:Q296955'));
    expect(query, contains('1.45'));
    expect(query, contains('2.10'));
    expect(query, contains('YEAR(?death) <= 1954'));
  });

  test('ScreensaverController prunes orphan history IDs when cache files are manually deleted', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_prune_');
    ScreensaverController? controller;
    try {
      final paintingsDir = Directory('${tempDir.path}/paintings')
        ..createSync(recursive: true);
      final fileA = File('${paintingsDir.path}/keep_painting_a.png');
      final fileB = File('${paintingsDir.path}/keep_painting_b.png');
      final fileDeleted = File('${paintingsDir.path}/delete_me_painting.png');
      _writeTestLandscapePng(fileA);
      _writeTestLandscapePng(fileB);
      _writeTestLandscapePng(fileDeleted);

      final repo = ArtworkRepository(cacheDir: tempDir);
      final initial = await repo.loadAllArtworks();
      expect(initial.any((a) => a.id == 'local-delete_me_painting'), isTrue);

      await repo.saveShownHistory([
        'local-keep_painting_a',
        'local-delete_me_painting',
        'local-keep_painting_b',
      ]);

      // Kullanıcının dosyayı diskten elle silmesini simüle et
      fileDeleted.deleteSync();

      controller = ScreensaverController(repository: repo);
      await controller.initialize();

      expect(
        controller.artworks.any((a) => a.id == 'local-delete_me_painting'),
        isFalse,
      );
      expect(
        controller.shownArtworkIds.contains('local-delete_me_painting'),
        isFalse,
      );
      final persistedHistory = await repo.loadShownHistory();
      expect(persistedHistory.contains('local-delete_me_painting'), isFalse);

      final catalogFile = File('${tempDir.path}/catalog.json');
      final catalogEntries =
          (jsonDecode(catalogFile.readAsStringSync()) as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(
        catalogEntries.any((e) => e['id'] == 'local-delete_me_painting'),
        isFalse,
      );
    } finally {
      controller?.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });

  test('ScreensaverController generates a fresh randomized order on every cycle without repeating the same sequence', () async {
    final tempDir = Directory.systemTemp.createTempSync('screensaver_rand_');
    ScreensaverController? controller;
    try {
      final paintingsDir = Directory('${tempDir.path}/paintings')
        ..createSync(recursive: true);
      for (int i = 1; i <= 6; i++) {
        _writeTestLandscapePng(File('${paintingsDir.path}/painting_$i.png'));
      }

      final repo = ArtworkRepository(cacheDir: tempDir);
      controller = ScreensaverController(repository: repo);
      await controller.initialize();

      final total = controller.artworks.length;
      expect(total, 8);

      final shown = <String>[controller.currentArtwork.id];
      for (int i = 0; i < total * 3 - 1; i++) {
        controller.nextArtwork();
        shown.add(controller.currentArtwork.id);
      }

      // Peş peşe aynı eser asla tekrarlanmamalı
      for (int i = 1; i < shown.length; i++) {
        expect(shown[i], isNot(shown[i - 1]));
      }

      // İlk tur tüm 8 benzersiz eseri ziyaret etmeli
      final cycle1 = shown.sublist(0, total);
      final cycle2 = shown.sublist(total, total * 2);
      final cycle3 = shown.sublist(total * 2, total * 3);
      expect(cycle1.toSet().length, total);
      expect(cycle2.sublist(0, total - 1).toSet().length, total - 1);
      expect(cycle2.sublist(0, total - 1).contains(cycle1.last), isFalse);

      // Ardışık turlar aynı sabit sırayı tekrarlamamalı
      expect(cycle2, isNot(equals(cycle1)));
      expect(cycle3, isNot(equals(cycle2)));
    } finally {
      controller?.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  });
}

class _TrackingArtworkRepository extends ArtworkRepository {
  int fetchCallCount = 0;

  _TrackingArtworkRepository({super.cacheDir});

  @override
  Future<Artwork?> fetchRandomOnlineArtwork({
    List<String> excludeIds = const [],
  }) async {
    fetchCallCount++;
    return null;
  }
}

void _writeTestLandscapePng(File file) {
  final bytes = <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
    0x00, 0x00, 0x00, 0x0D, // IHDR length
    0x49, 0x48, 0x44, 0x52, // IHDR
    0x00, 0x00, 0x06, 0x40, // width = 1600
    0x00, 0x00, 0x03, 0x84, // height = 900
    ...List.filled(55000, 0),
  ];
  file.writeAsBytesSync(bytes);
}
