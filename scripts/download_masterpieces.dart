import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:the_frame_screensaver/core/models/artwork.dart';
import 'package:the_frame_screensaver/data/artwork_repository.dart';

void main(List<String> args) async {
  final isNudeMode = args.contains('--nude') || args.contains('--genre=nude');
  final countArg = args.where((a) => !a.startsWith('-')).firstOrNull;
  final targetCount = countArg != null ? int.tryParse(countArg) ?? 20 : 20;
  stdout.writeln(
    isNudeMode
        ? '🎨 İndirme başlatılıyor: Hedef $targetCount yeni klasik nü şaheser...'
        : '🎨 İndirme başlatılıyor: Hedef $targetCount yeni şaheser...',
  );

  final repo = ArtworkRepository();
  await repo.init();

  final initial = await repo.loadAllArtworks();
  final excludeIds = <String>{};
  for (final art in initial) {
    excludeIds.add(art.id);
    if (art.id.startsWith('local-')) {
      excludeIds.add(art.id.substring(6));
    }
  }
  stdout.writeln('Mevcut koleksiyon boyutu: ${initial.length} eser');

  final museums = List<ClassicalMuseumCollection>.from(
    ArtworkRepository.classicalMuseumCollections,
  );
  final exhaustedMuseums = <String>{};
  int museumCursor = 0;

  final downloadedArtworks = <Artwork>[];
  int attempts = 0;
  const maxAttempts = 150;

  while (downloadedArtworks.length < targetCount && attempts < maxAttempts) {
    attempts++;
    stdout.write('[$attempts/$maxAttempts] Eser aranıyor... ');
    try {
      Artwork? art;
      if (isNudeMode) {
        art = await repo.fetchClassicalNudeMasterpiece(
          excludeIds: excludeIds.toList(),
        );
        if (art == null) {
          stdout.writeln('⏭️ (uygun başka klasik nü şaheser kalmadı)');
          break;
        }
      } else if (exhaustedMuseums.length < museums.length) {
        ClassicalMuseumCollection? selected;
        for (int i = 0; i < museums.length; i++) {
          final idx = (museumCursor + i) % museums.length;
          final candidate = museums[idx];
          if (!exhaustedMuseums.contains(candidate.qid)) {
            selected = candidate;
            museumCursor = (idx + 1) % museums.length;
            break;
          }
        }
        if (selected != null) {
          art = await repo.fetchFromClassicalMuseum(
            museum: selected,
            excludeIds: excludeIds.toList(),
          );
          if (art == null) {
            exhaustedMuseums.add(selected.qid);
          }
        }
      } else {
        art = await repo.fetchRandomOnlineArtwork(
          excludeIds: excludeIds.toList(),
        );
      }

      if (art != null) {
        excludeIds.add(art.id);
        downloadedArtworks.add(art);
        stdout.writeln(
          '✅ [+${downloadedArtworks.length}/$targetCount] ${art.artist} - "${art.title}" (${art.year}) [${art.museum}]',
        );
      } else {
        stdout.writeln('⏭️ (kriterlere uymayan eser atlandı)');
      }
    } catch (e) {
      stdout.writeln('❌ Hata: $e');
    }
    await Future.delayed(const Duration(milliseconds: 900));
  }

  final finalArtworks = await repo.loadAllArtworks();
  final displayIds = finalArtworks.map((a) => a.id).toSet();
  final displayFiles = finalArtworks
      .where((a) => a.localFilePath != null)
      .map((a) => p.basename(a.localFilePath!))
      .toSet();

  bool hasUnexpectedMissing = false;
  for (final art in downloadedArtworks) {
    final fileName =
        art.localFilePath != null ? p.basename(art.localFilePath!) : null;
    final present = displayIds.contains(art.id) ||
        (fileName != null && displayFiles.contains(fileName));
    if (!present) {
      hasUnexpectedMissing = true;
      stderr.writeln(
        '❌ HATA: İndirilen eser gösterim listesinde bulunamadı: ${art.id} (${art.title})',
      );
    }
  }

  final home = Platform.environment['HOME'] ?? '';
  final paintingsDir = Directory(
    p.join(home, '.cache', 'the_frame_screensaver', 'paintings'),
  );
  int diskFilesCount = 0;
  int excludedFilteredCount = 0;
  if (await paintingsDir.exists()) {
    final entities = await paintingsDir.list().toList();
    entities.sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entities) {
      if (entity is! File) continue;
      final fileName = p.basename(entity.path);
      final ext = p.extension(fileName).toLowerCase();
      if (ext != '.jpg' && ext != '.jpeg' && ext != '.png') continue;
      diskFilesCount++;

      if (displayFiles.contains(fileName)) continue;

      final baseNoExt = p.basenameWithoutExtension(fileName);
      final String reason;
      if (ArtworkRepository.isViolentOrInappropriate(baseNoExt)) {
        reason = 'şiddet/hassas tema filtresi';
        excludedFilteredCount++;
      } else if (await entity.length() <= 50000) {
        reason = 'dosya boyutu <= 50KB';
        excludedFilteredCount++;
      } else if (!ArtworkRepository.isLandscapeJpeg(entity)) {
        reason = 'geniş ekran (1.45-2.15) veya çözünürlük kriteri dışı';
        excludedFilteredCount++;
      } else if (ArtworkRepository.hasFrameOrExcessiveBorders(entity)) {
        reason = 'çerçeve veya aşırı beyaz kenarlık filtresi';
        excludedFilteredCount++;
      } else {
        reason = 'beklenmedik eksiklik (katalog/gösterim listesinde yok)';
        hasUnexpectedMissing = true;
      }
      stdout.writeln('ℹ️ Gösterim dışı dosya: $fileName -> Sebep: $reason');
    }
  }

  final bundledCount =
      finalArtworks.where((a) => a.localFilePath == null).length;
  final diskListedCount =
      finalArtworks.where((a) => a.localFilePath != null).length;

  stdout.writeln(
    '\n🎉 Tamamlandı! Başarıyla ${downloadedArtworks.length} yeni şaheser indirildi.',
  );
  stdout.writeln(
    '📋 Güncel gösterim listesi: ${finalArtworks.length} eser ($bundledCount dahili + $diskListedCount disk).',
  );
  stdout.writeln(
    '📁 Disk taraması: $diskFilesCount dosya ($diskListedCount gösterimde, $excludedFilteredCount filtre gereği hariç).',
  );

  if (hasUnexpectedMissing) {
    stderr.writeln(
      '❌ Doğrulama başarısız: Gösterim listesinde eksik eser tespit edildi.',
    );
    exitCode = 1;
  }

  await stdout.flush();
  await stderr.flush();
  exit(exitCode);
}
