import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import '../core/models/artwork.dart';
import '../core/models/frame_settings.dart';

class ClassicalMuseumCollection {
  final String qid;
  final String name;
  final int minSitelinks;
  final String? fixedArtistQid;
  final String? fixedArtistName;

  const ClassicalMuseumCollection({
    required this.qid,
    required this.name,
    this.minSitelinks = 2,
    this.fixedArtistQid,
    this.fixedArtistName,
  });
}

class ArtworkRepository {
  static const String _catalogFileName = 'catalog.json';
  static const String _paintingsDirName = 'paintings';
  static const String _settingsFileName = 'settings.json';
  static const String _shownHistoryFileName = 'shown_history.json';

  final Directory? _customCacheDir;
  final Directory? _customConfigDir;

  late Directory _cacheDir;
  late Directory _paintingsDir;
  late File _catalogFile;
  late Directory _configDir;
  late File _settingsFile;
  late File _shownHistoryFile;

  bool _initialized = false;
  Future<void> _historyWriteQueue = Future<void>.value();
  final Map<String, List<Map<String, String>>> _museumQueryCache = {};
  List<Map<String, String>>? _nudeCandidatesCache;

  static const List<ClassicalMuseumCollection> classicalMuseumCollections = [
    ClassicalMuseumCollection(
      qid: 'Q3044768',
      name: 'Musée du Louvre, Paris',
      minSitelinks: 4,
    ),
    ClassicalMuseumCollection(
      qid: 'Q160112',
      name: 'Museo del Prado, Madrid',
      minSitelinks: 4,
    ),
    ClassicalMuseumCollection(
      qid: 'Q95569',
      name: 'Kunsthistorisches Museum, Vienna',
      minSitelinks: 2,
    ),
    ClassicalMuseumCollection(
      qid: 'Q51252',
      name: 'Uffizi Gallery, Florence',
      minSitelinks: 2,
    ),
    ClassicalMuseumCollection(
      qid: 'Q190804',
      name: 'Rijksmuseum, Amsterdam',
      minSitelinks: 2,
    ),
    ClassicalMuseumCollection(
      qid: 'Q180788',
      name: 'The National Gallery, London',
      minSitelinks: 3,
    ),
    ClassicalMuseumCollection(
      qid: 'Q23402',
      name: "Musée d'Orsay, Paris",
      minSitelinks: 3,
    ),
    ClassicalMuseumCollection(
      qid: 'Q844926',
      name: 'MUNCH Museum, Oslo',
      minSitelinks: 0,
      fixedArtistQid: 'Q41406',
      fixedArtistName: 'Edvard Munch',
    ),
    ClassicalMuseumCollection(
      qid: 'Q224124',
      name: 'Van Gogh Museum, Amsterdam',
      minSitelinks: 1,
    ),
    ClassicalMuseumCollection(
      qid: 'Q303139',
      name: 'Österreichische Galerie Belvedere, Vienna',
      minSitelinks: 1,
    ),
  ];

  ArtworkRepository({
    Directory? cacheDir,
    Directory? configDir,
  })  : _customCacheDir = cacheDir,
        _customConfigDir = configDir;

  // MSI 27" PRO MP275Q (2560x1440 WQHD 16:9 = 1.78) monitöre tam uyumlu
  // Geniş Ekran (Widescreen >= 1.45..2.10) Dahili Yağlıboya Şaheserler
  static const List<Artwork> bundledMasterpieces = [
    Artwork(
      id: 'met-436105',
      title: 'The Death of Socrates',
      artist: 'Jacques Louis David',
      year: '1787',
      medium: 'Oil on canvas',
      museum: 'The Metropolitan Museum of Art, New York',
      assetPath: 'assets/paintings/david_socrates.jpg',
    ),
    Artwork(
      id: 'met-437658',
      title: 'Study for "A Sunday on La Grande Jatte"',
      artist: 'Georges Seurat',
      year: '1884',
      medium: 'Oil on canvas',
      museum: 'The Metropolitan Museum of Art, New York',
      assetPath: 'assets/paintings/seurat_grande_jatte.jpg',
    ),
  ];

  // Curated Multi-Museum Masterpieces (MoMA, Uffizi, Rijksmuseum, Mauritshuis, National Gallery London, etc.)
  // Strictly Landscape (Ratio >= 1.25, 4K High Resolution via Wikimedia Commons Special:FilePath)
  static const List<Map<String, String>> curatedMuseumPool = [
    {
      'id': 'gap-starry-night',
      'title': 'The Starry Night',
      'artist': 'Vincent van Gogh',
      'year': '1889',
      'medium': 'Oil on canvas',
      'museum': 'Museum of Modern Art, New York',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Vincent_van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-venus',
      'title': 'The Birth of Venus',
      'artist': 'Sandro Botticelli',
      'year': 'c. 1484–1486',
      'medium': 'Tempera on canvas',
      'museum': 'Uffizi Gallery, Florence',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Sandro_Botticelli_-_La_nascita_di_Venere_-_Google_Art_Project_-_edited.jpg?width=3840',
    },
    {
      'id': 'gap-turner-temeraire',
      'title': 'The Fighting Temeraire',
      'artist': 'J. M. W. Turner',
      'year': '1839',
      'medium': 'Oil on canvas',
      'museum': 'The National Gallery, London',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/The_Fighting_Temeraire,_JMW_Turner,_National_Gallery.jpg?width=3840',
    },
    {
      'id': 'gap-haywain',
      'title': 'The Hay Wain',
      'artist': 'John Constable',
      'year': '1821',
      'medium': 'Oil on canvas',
      'museum': 'The National Gallery, London',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/John_Constable_-_The_Hay_Wain_(1821).jpg?width=3840',
    },
    {
      'id': 'gap-bierstadt-sierra',
      'title': 'Among the Sierra Nevada, California',
      'artist': 'Albert Bierstadt',
      'year': '1868',
      'medium': 'Oil on canvas',
      'museum': 'Smithsonian American Art Museum',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Albert_Bierstadt_-_Among_the_Sierra_Nevada,_California_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-bierstadt-rocky',
      'title': 'A Storm in the Rocky Mountains, Mt. Rosalie',
      'artist': 'Albert Bierstadt',
      'year': '1866',
      'medium': 'Oil on canvas',
      'museum': 'Brooklyn Museum, New York',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Albert_Bierstadt_-_A_Storm_in_the_Rocky_Mountains,_Mt._Rosalie_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-bruegel-hunters',
      'title': 'The Hunters in the Snow',
      'artist': 'Pieter Bruegel the Elder',
      'year': '1565',
      'medium': 'Oil on wood panel',
      'museum': 'Kunsthistorisches Museum, Vienna',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Pieter_Bruegel_the_Elder_-_Hunters_in_the_Snow_(Winter)_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-bruegel-babel',
      'title': 'The Tower of Babel',
      'artist': 'Pieter Bruegel the Elder',
      'year': '1563',
      'medium': 'Oil on wood panel',
      'museum': 'Kunsthistorisches Museum, Vienna',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Pieter_Bruegel_the_Elder_-_The_Tower_of_Babel_(Vienna)_-_Google_Art_Project_-_edited.jpg?width=3840',
    },
    {
      'id': 'gap-church-cotopaxi',
      'title': 'Cotopaxi',
      'artist': 'Frederic Edwin Church',
      'year': '1862',
      'medium': 'Oil on canvas',
      'museum': 'Detroit Institute of Arts',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Frederic_Edwin_Church_-_Cotopaxi_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-church-aurora',
      'title': 'Aurora Borealis',
      'artist': 'Frederic Edwin Church',
      'year': '1865',
      'medium': 'Oil on canvas',
      'museum': 'Smithsonian American Art Museum',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Frederic_Edwin_Church_-_Aurora_Borealis_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-hokusai-wave',
      'title': 'Under the Wave off Kanagawa (The Great Wave)',
      'artist': 'Katsushika Hokusai',
      'year': 'c. 1831',
      'medium': 'Woodblock print',
      'museum': 'Tokyo National Museum',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Great_Wave_off_Kanagawa2.jpg?width=3840',
    },
    {
      'id': 'gap-friedrich-tree',
      'title': 'The Lone Tree (Der einsame Baum)',
      'artist': 'Caspar David Friedrich',
      'year': '1822',
      'medium': 'Oil on canvas',
      'museum': 'Alte Nationalgalerie, Berlin',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Caspar_David_Friedrich_-_Der_einsame_Baum_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-monet-sunrise',
      'title': 'Impression, Sunrise',
      'artist': 'Claude Monet',
      'year': '1872',
      'medium': 'Oil on canvas',
      'museum': 'Musée Marmottan Monet, Paris',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Claude_Monet,_Impression,_soleil_levant.jpg?width=3840',
    },
    {
      'id': 'gap-caillebotte-rain',
      'title': 'Paris Street; Rainy Day',
      'artist': 'Gustave Caillebotte',
      'year': '1877',
      'medium': 'Oil on canvas',
      'museum': 'Art Institute of Chicago',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Gustave_Caillebotte_-_Paris_Street;_Rainy_Day_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-voogd-pines',
      'title': 'Italian Landscape with Umbrella Pines',
      'artist': 'Hendrik Voogd',
      'year': '1807',
      'medium': 'Oil on canvas',
      'museum': 'Rijksmuseum, Amsterdam',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Hendrik_Voogd_-_Italian_landscape_with_Umbrella_Pines.jpg?width=3840',
    },
    {
      'id': 'gap-avercamp-ice',
      'title': 'Winter Landscape with Ice Skaters',
      'artist': 'Hendrick Avercamp',
      'year': 'c. 1608',
      'medium': 'Oil on panel',
      'museum': 'Rijksmuseum, Amsterdam',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Hendrick_Avercamp_-_Winterlandschap_met_ijsvermaak.jpg?width=3840',
    },
    {
      'id': 'gap-canaletto-bucentaur',
      'title': 'Bucentaur\'s Return to the Pier by the Palazzo Ducale',
      'artist': 'Canaletto',
      'year': 'c. 1730',
      'medium': 'Oil on canvas',
      'museum': 'Pushkin State Museum of Fine Arts, Moscow',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Canaletto_-_Bucentaur%27s_return_to_the_pier_by_the_Palazzo_Ducale_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-rembrandt-tulp',
      'title': 'The Anatomy Lesson of Dr. Nicolaes Tulp',
      'artist': 'Rembrandt van Rijn',
      'year': '1632',
      'medium': 'Oil on canvas',
      'museum': 'Mauritshuis, The Hague',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Rembrandt_-_The_Anatomy_Lesson_of_Dr_Nicolaes_Tulp.jpg?width=3840',
    },
    {
      'id': 'gap-cole-oxbow',
      'title': 'The Oxbow (View from Mount Holyoke)',
      'artist': 'Thomas Cole',
      'year': '1836',
      'medium': 'Oil on canvas',
      'museum': 'The Metropolitan Museum of Art, New York',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Cole_Thomas_The_Oxbow_(The_Connecticut_River_near_Northampton_1836).jpg?width=3840',
    },
    {
      'id': 'gap-friedrich-monk',
      'title': 'The Monk by the Sea',
      'artist': 'Caspar David Friedrich',
      'year': '1808–1810',
      'medium': 'Oil on canvas',
      'museum': 'Alte Nationalgalerie, Berlin',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Caspar_David_Friedrich_-_Der_M%C3%B6nch_am_Meer_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-cezanne-mont',
      'title': 'Mont Sainte-Victoire and Château Noir',
      'artist': 'Paul Cézanne',
      'year': '1904–1906',
      'medium': 'Oil on canvas',
      'museum': 'Bridgestone Museum of Art, Tokyo',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Paul_Cezanne_-_Mont_Sainte-Victoire_and_Ch%C3%A2teau_Noir_-_Google_Art_Project.jpg?width=3840',
    },
    {
      'id': 'gap-pissarro-boulevard',
      'title': 'Boulevard Montmartre, Morning, Cloudy Weather',
      'artist': 'Camille Pissarro',
      'year': '1897',
      'medium': 'Oil on canvas',
      'museum': 'National Gallery of Victoria, Melbourne',
      'url': 'https://commons.wikimedia.org/wiki/Special:FilePath/Camille_Pissarro_-_Boulevard_Montmartre%2C_morning%2C_cloudy_weather_-_Google_Art_Project.jpg?width=3840',
    },
  ];

  // Verified Met Museum IDs for additional landscape variety (Bundled IDs 436535, 436105, 436528, 437658 excluded to prevent duplication)
  static const List<int> curatedLandscapeMetIds = [
    437056, // Memling - Tommaso Portinari (1.53)
    437053, // Meléndez - The Afternoon Meal (1.45)
    435883, // Cézanne - Still Life with Apples and Pears (1.30)
    438815, // Turner - The Grand Canal, Venice (1.61)
    438821, // Turner - Venice from Madonna (1.50)
    437135, // Monet - The Parc Monceau (1.30)
    437372, // Pissarro - Boulevard Montmartre (1.28)
    437430, // Renoir - By the Seashore (1.30)
    437532, // Rousseau - The Repast of the Lion (1.33)
    437326, // Poussin - Blind Orion (1.44)
  ];

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final home = Platform.environment['HOME'] ?? '';
    _cacheDir = _customCacheDir ?? Directory(p.join(home, '.cache', 'the_frame_screensaver'));
    _paintingsDir = Directory(p.join(_cacheDir.path, _paintingsDirName));
    _catalogFile = File(p.join(_cacheDir.path, _catalogFileName));
    _shownHistoryFile = File(p.join(_cacheDir.path, _shownHistoryFileName));

    _configDir = _customConfigDir ?? Directory(p.join(home, '.config', 'the_frame_screensaver'));
    _settingsFile = File(p.join(_configDir.path, _settingsFileName));

    if (!await _cacheDir.exists()) {
      await _cacheDir.create(recursive: true);
    }

    if (!await _paintingsDir.exists()) {
      await _paintingsDir.create(recursive: true);
    }

    if (!await _configDir.exists()) {
      await _configDir.create(recursive: true);
    }
  }

  /// Diskte kayıtlı daha önce gösterilen tablo kimliklerini (~/.cache/the_frame_screensaver/shown_history.json) yükler
  Future<List<String>> loadShownHistory() async {
    await init();
    if (await _shownHistoryFile.exists()) {
      try {
        final content = await _shownHistoryFile.readAsString();
        final list = jsonDecode(content) as List<dynamic>;
        return list.map((e) => e.toString()).toList();
      } catch (_) {}
    }
    return [];
  }

  /// Gösterilen tablo kimliklerini diske atomik ve sıralı olarak kaydeder
  Future<void> saveShownHistory(List<String> history) {
    final snapshot = List<String>.from(history);
    _historyWriteQueue = _historyWriteQueue.then((_) async {
      await init();
      try {
        if (!await _cacheDir.exists()) {
          await _cacheDir.create(recursive: true);
        }
        final tmpFile = File('${_shownHistoryFile.path}.tmp');
        await tmpFile.writeAsString(jsonEncode(snapshot), flush: true);
        await tmpFile.rename(_shownHistoryFile.path);
      } catch (_) {}
    });
    return _historyWriteQueue;
  }

  /// Gösterim geçmişi dosyasını temizler / sıfırlar
  Future<void> clearShownHistory() async {
    await init();
    try {
      if (await _shownHistoryFile.exists()) {
        await _shownHistoryFile.delete();
      }
    } catch (_) {}
  }

  /// Loads saved frame settings from ~/.config/the_frame_screensaver/settings.json
  Future<FrameSettings> loadSettings() async {
    await init();
    if (await _settingsFile.exists()) {
      try {
        final content = await _settingsFile.readAsString();
        final map = jsonDecode(content) as Map<String, dynamic>;
        return FrameSettings.fromJson(map);
      } catch (_) {}
    }
    return const FrameSettings();
  }

  /// Persists frame settings to ~/.config/the_frame_screensaver/settings.json
  Future<void> saveSettings(FrameSettings settings) async {
    await init();
    try {
      if (!await _configDir.exists()) {
        await _configDir.create(recursive: true);
      }
      final jsonStr =
          const JsonEncoder.withIndent('  ').convert(settings.toJson());
      await _settingsFile.writeAsString(jsonStr);
    } catch (_) {}
  }

  static bool isLandscapeJpeg(File file) {
    try {
      if (!file.existsSync()) return true;
      final raf = file.openSync();
      final bytes = raf.readSync(65536);
      raf.closeSync();
      if (bytes.length < 24) return false;

      // PNG IHDR desteği (manuel indirilen PNG dosyaları için)
      if (bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47) {
        final w = (bytes[16] << 24) |
            (bytes[17] << 16) |
            (bytes[18] << 8) |
            bytes[19];
        final h = (bytes[20] << 24) |
            (bytes[21] << 16) |
            (bytes[22] << 8) |
            bytes[23];
        if (h > 0) {
          final ratio = w / h;
          return ratio >= 1.45 && ratio <= 2.15 && h >= 800;
        }
        return false;
      }

      // JPEG SOI (0xFF 0xD8) kontrolü ve segment bazlı SOF0..SOF3 ayrıştırması
      // (EXIF/APP1 içerisindeki küçük önizleme veya rastgele baytlara aldanmaz)
      if (bytes[0] != 0xFF || bytes[1] != 0xD8) {
        return true;
      }

      int i = 2;
      while (i < bytes.length - 1) {
        if (bytes[i] != 0xFF) {
          i++;
          continue;
        }
        // Ardışık 0xFF dolgu baytlarını atla
        while (i < bytes.length && bytes[i] == 0xFF) {
          i++;
        }
        if (i >= bytes.length) break;

        final marker = bytes[i];
        i++;

        // EOI (0xD9) veya SOS (0xDA): sıkıştırılmış görüntü verisi başladı
        if (marker == 0xD9 || marker == 0xDA) break;
        // Uzunluk alanı olmayan tekil işaretçiler
        if (marker == 0x00 ||
            marker == 0x01 ||
            (marker >= 0xD0 && marker <= 0xD8)) {
          continue;
        }

        if (i + 1 >= bytes.length) break;
        final segLen = (bytes[i] << 8) | bytes[i + 1];
        if (segLen < 2) break;

        // SOF0..SOF3 (0xC0..0xC3) gerçek görüntü boyutlarını içerir
        if (marker >= 0xC0 && marker <= 0xC3) {
          if (i + 6 < bytes.length) {
            final h = (bytes[i + 3] << 8) | bytes[i + 4];
            final w = (bytes[i + 5] << 8) | bytes[i + 6];
            if (h > 0) {
              final ratio = w / h;
              // MSI 27" PRO MP275Q (2560x1440 WQHD 16:9 = 1.78) için sıkı geniş ekran filtresi:
              // Yalnızca 1.45 (3:2) ile 2.15 arasındaki geniş yatay tablolar kabul edilir;
              // kareye yakın (4:3, 5:4) veya dikey tablolar zorlanmaz ve gösterilmez.
              return ratio >= 1.45 && ratio <= 2.15 && h >= 800;
            }
          }
          break;
        }

        i += segLen;
      }
    } catch (_) {}
    return true;
  }

  /// Kenarlık ve Çerçeve Analizi:
  /// Tablo fotoğrafının etrafında sonradan çekilmiş müze çerçevesi (ahşap/yaldız)
  /// veya bitmemiş taslakların etrafındaki aşırı beyaz/çiğ tuval kenarlıklarını tespit eder.
  static bool hasFrameOrExcessiveBorders(File file) {
    try {
      if (!file.existsSync()) return false;
      final bytes = file.readAsBytesSync();
      final image = img.decodeJpg(bytes);
      if (image == null) return false;

      final w = image.width;
      final h = image.height;
      final bH = (h * 0.03).round().clamp(2, 50);
      final bW = (w * 0.03).round().clamp(2, 50);

      // Üst kenar örneklemesi
      double topSum = 0;
      int topCount = 0;
      for (int y = 0; y < bH; y += 2) {
        for (int x = 0; x < w; x += 4) {
          final p = image.getPixel(x, y);
          topSum += (p.r + p.g + p.b) / 3.0;
          topCount++;
        }
      }
      final topMean = topCount > 0 ? topSum / topCount : 0.0;

      // Alt kenar örneklemesi
      double botSum = 0;
      int botCount = 0;
      for (int y = h - bH; y < h; y += 2) {
        for (int x = 0; x < w; x += 4) {
          final p = image.getPixel(x, y);
          botSum += (p.r + p.g + p.b) / 3.0;
          botCount++;
        }
      }
      final botMean = botCount > 0 ? botSum / botCount : 0.0;

      // Sol kenar örneklemesi
      double leftSum = 0;
      int leftCount = 0;
      for (int y = 0; y < h; y += 4) {
        for (int x = 0; x < bW; x += 2) {
          final p = image.getPixel(x, y);
          leftSum += (p.r + p.g + p.b) / 3.0;
          leftCount++;
        }
      }
      final leftMean = leftCount > 0 ? leftSum / leftCount : 0.0;

      // Sağ kenar örneklemesi
      double rightSum = 0;
      int rightCount = 0;
      for (int y = 0; y < h; y += 4) {
        for (int x = w - bW; x < w; x += 2) {
          final p = image.getPixel(x, y);
          rightSum += (p.r + p.g + p.b) / 3.0;
          rightCount++;
        }
      }
      final rightMean = rightCount > 0 ? rightSum / rightCount : 0.0;

      // İç bölge (resmin gövdesi, %25-%75)
      double innerSum = 0;
      int innerCount = 0;
      for (int y = (h * 0.25).round(); y < (h * 0.75).round(); y += 8) {
        for (int x = (w * 0.25).round(); x < (w * 0.75).round(); x += 8) {
          final p = image.getPixel(x, y);
          innerSum += (p.r + p.g + p.b) / 3.0;
          innerCount++;
        }
      }
      final innerMean = innerCount > 0 ? innerSum / innerCount : 0.0;

      // Kural 1: Dış Çerçeveli Fotoğraf (Kenarların hepsi iç resimden bariz parlak/açık renk çerçeve)
      final minBorder = [topMean, botMean, leftMean, rightMean].reduce((a, b) => a < b ? a : b);
      if (minBorder > 170 && innerMean < 130) {
        return true;
      }

      // Kural 2: Aşırı Beyaz/Çiğ Kenarlık (Üst ve alt > 195 veya 2'den fazla kenar > 195)
      int brightBorders = 0;
      if (topMean > 195) brightBorders++;
      if (botMean > 195) brightBorders++;
      if (leftMean > 195) brightBorders++;
      if (rightMean > 195) brightBorders++;

      if (brightBorders >= 2 && (topMean > 200 || botMean > 200)) {
        return true;
      }

      return false;
    } catch (_) {
      return false;
    }
  }

  /// Ekran koruyucunun huzurlu, estetik atmosferini bozan aşırı şiddet,
  /// dehşet, ceset, şehit edilme veya kafa kesme temalı eserleri filtreler.
  static bool isViolentOrInappropriate(String title, [String? description]) {
    const forbidden = [
      'perseus',
      'medusa',
      'slaughter',
      'massacre',
      'execution',
      'behead',
      'decapitat',
      'severed',
      'torture',
      'martyr',
      'corpse',
      'cadaver',
      'murder',
      'slaying',
      'assassin',
      'abduction',
      'rape',
      'mutilat',
      'crucifix',
      'horror',
      'cannibal',
      'guillotine',
      'gallows',
      'hanging',
      'skeleton',
      'carcass',
      'nightmarish',
      'suicide',
      'brothel',
    ];
    final t = title.toLowerCase();
    final d = (description ?? '').toLowerCase();
    for (final kw in forbidden) {
      if (t.contains(kw) || d.contains(kw)) {
        return true;
      }
    }
    return false;
  }

  static const Map<String, String> _defaultHttpHeaders = {
    'User-Agent':
        'TheFrameScreensaver/1.0 (Linux; x86_64; contact: art-screensaver@local.org)',
    'Accept': 'image/jpeg,image/*,*/*',
  };

  /// HTML etiketlerini, gizli Wikimedia/Wikidata bloklarını ve QuickStatements
  /// (title QS:, date QS:, label QS:) artıklarını temizler.
  static String sanitizeMetadataText(String raw) {
    if (raw.isEmpty) return '';
    var cleaned = raw
        .replaceAll(
          RegExp(
            r'<div[^>]*display:\s*none[^>]*>.*?</div>',
            caseSensitive: false,
            dotAll: true,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'<span[^>]*noprint[^>]*>.*?</span>',
            caseSensitive: false,
            dotAll: true,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(r'<br\s*/?>|</(?:div|p|li|tr|td)>', caseSensitive: false),
          ' ',
        )
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#160;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&ndash;', '–')
        .replaceAll('&mdash;', '—')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .replaceAll(
          RegExp(r'Edit this at Wikidata', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(
            r'\s*(?:title|date|label)?\s*QS:.*$',
            caseSensitive: false,
            dotAll: true,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned;
  }

  /// Ressam adındaki yaşam yıllarını, parantez içi notları ve Wikimedia rol
  /// eklerini ("– artist", "– Creator Details") ayıklar.
  static String sanitizeArtistName(String raw) {
    final cleaned = sanitizeMetadataText(raw);
    if (cleaned.isEmpty) return '';
    final cutMatch = RegExp(
      r'\(| – | — | - artist\b| - creator\b',
      caseSensitive: false,
    ).firstMatch(cleaned);
    final base = cutMatch != null ? cleaned.substring(0, cutMatch.start) : cleaned;
    return base.replaceAll(RegExp(r'[,;:\-]+$'), '').trim();
  }

  static double? _detectAutoFocalY(String titleLower) {
    if (titleLower.contains('portrait') ||
        titleLower.contains('madame') ||
        titleLower.contains('monsieur') ||
        titleLower.contains('lady') ||
        titleLower.contains('woman') ||
        titleLower.contains('family')) {
      return -0.60;
    }
    return null;
  }

  Future<File?> _downloadAndValidatePainting(
    String imgUrl,
    String targetFilePath, {
    Map<String, String>? headers,
  }) async {
    final imgResponse = await http
        .get(Uri.parse(imgUrl), headers: headers ?? _defaultHttpHeaders)
        .timeout(const Duration(seconds: 25));

    if (imgResponse.statusCode != 200 || imgResponse.bodyBytes.length <= 50000) {
      return null;
    }

    final file = File(targetFilePath);
    await file.writeAsBytes(imgResponse.bodyBytes);

    if (!isLandscapeJpeg(file) || hasFrameOrExcessiveBorders(file)) {
      await file.delete();
      return null;
    }
    return file;
  }

  static String _humanizeFilename(String baseNameNoExt) {
    final words = baseNameNoExt
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .toList();
    return words.isEmpty ? 'Untitled Artwork' : words.join(' ');
  }

  static bool _isGenericLocalArchive(Artwork art) =>
      art.id.startsWith('local-') && art.artist == 'Archive Collection';

  Future<void> _writeCatalogAtomically(List<Artwork> artworks) async {
    if (!await _cacheDir.exists()) {
      await _cacheDir.create(recursive: true);
    }
    final catalogJson = jsonEncode(
      artworks
          .where((a) => a.localFilePath != null)
          .map((a) => a.toJson())
          .toList(),
    );
    final tmpFile = File('${_catalogFile.path}.tmp');
    await tmpFile.writeAsString(catalogJson, flush: true);
    await tmpFile.rename(_catalogFile.path);
  }

  /// Loads all artworks: strictly landscape (aspect ratio >= 1.45) with valid files (> 50KB),
  /// including any manually downloaded paintings in the archive directory.
  Future<List<Artwork>> loadAllArtworks() => _loadAllArtworks();

  Future<List<Artwork>> _loadAllArtworks({
    String? skipAutoRegisterFileName,
  }) async {
    await init();

    final artworks = <Artwork>[...bundledMasterpieces];
    final seenUrls = <String>{};
    final seenKeys = <String>{};
    final seenFileNames = <String>{};
    final indexByFileName = <String, int>{};
    bool catalogUpdated = false;

    for (final b in bundledMasterpieces) {
      seenKeys.add('${slugify(b.artist)}_${slugify(b.title)}');
    }

    if (await _catalogFile.exists()) {
      try {
        final content = await _catalogFile.readAsString();
        final list = jsonDecode(content) as List<dynamic>;
        for (final item in list) {
          final art = Artwork.fromJson(item as Map<String, dynamic>);
          if (art.localFilePath == null) {
            catalogUpdated = true;
            continue;
          }

          final f = File(art.localFilePath!);
          final fileName = p.basename(art.localFilePath!);
          final key = '${slugify(art.artist)}_${slugify(art.title)}';
          final url = art.remoteImageUrl;

          // Şiddet / dehşet filtresi
          if (isViolentOrInappropriate(art.title)) {
            catalogUpdated = true;
            continue;
          }

          if (seenFileNames.contains(fileName)) {
            final existingIdx = indexByFileName[fileName];
            if (existingIdx != null &&
                _isGenericLocalArchive(artworks[existingIdx]) &&
                !_isGenericLocalArchive(art)) {
              final old = artworks[existingIdx];
              final oldKey = '${slugify(old.artist)}_${slugify(old.title)}';
              if (!seenKeys.contains(key) &&
                  (url == null || !seenUrls.contains(url)) &&
                  !artworks.any((a) => a.id == art.id) &&
                  await f.exists() &&
                  await f.length() > 50000 &&
                  isLandscapeJpeg(f)) {
                seenKeys.remove(oldKey);
                if (old.remoteImageUrl != null) {
                  seenUrls.remove(old.remoteImageUrl);
                }
                artworks[existingIdx] = art;
                seenKeys.add(key);
                if (url != null) seenUrls.add(url);
              }
            }
            catalogUpdated = true;
            continue;
          }

          // Yinelenen (Duplicate) koruması
          if (seenKeys.contains(key) ||
              (url != null && seenUrls.contains(url)) ||
              artworks.any((a) => a.id == art.id)) {
            catalogUpdated = true;
            continue;
          }

          if (await f.exists() &&
              await f.length() > 50000 &&
              isLandscapeJpeg(f)) {
            artworks.add(art);
            indexByFileName[fileName] = artworks.length - 1;
            seenKeys.add(key);
            seenFileNames.add(fileName);
            if (url != null) seenUrls.add(url);
          } else {
            catalogUpdated = true;
          }
        }
      } catch (_) {}
    }

    // Arşiv klasöründeki (manuel veya katalog dışı) tüm geçerli tabloları tara ve dahil et
    if (await _paintingsDir.exists()) {
      final entities = await _paintingsDir.list().toList();
      entities.sort((a, b) => a.path.compareTo(b.path));
      for (final entity in entities) {
        if (entity is! File) continue;
        final fileName = p.basename(entity.path);
        if (skipAutoRegisterFileName != null &&
            fileName == skipAutoRegisterFileName) {
          continue;
        }
        final ext = p.extension(fileName).toLowerCase();
        if (ext != '.jpg' && ext != '.jpeg' && ext != '.png') continue;
        if (seenFileNames.contains(fileName)) continue;

        final baseNoExt = p.basenameWithoutExtension(fileName);
        if (isViolentOrInappropriate(baseNoExt)) continue;

        final slug = slugify(baseNoExt);
        if (slug.isEmpty) continue;
        final id = 'local-$slug';
        if (artworks.any((a) => a.id == id)) continue;

        if (await entity.length() > 50000 &&
            isLandscapeJpeg(entity) &&
            !hasFrameOrExcessiveBorders(entity)) {
          final art = Artwork(
            id: id,
            title: _humanizeFilename(baseNoExt),
            artist: 'Archive Collection',
            year: '',
            medium: 'Oil on canvas',
            museum: 'Local Archive',
            localFilePath: entity.path,
          );
          artworks.add(art);
          seenFileNames.add(fileName);
          catalogUpdated = true;
        }
      }
    }

    if (catalogUpdated) {
      try {
        await _writeCatalogAtomically(artworks);
      } catch (_) {}
    }

    return artworks;
  }

  /// Diakritik (aksanlı) harfleri temiz ASCII karşılıklarına dönüştürerek
  /// dosya adı çakışmalarını ve harf düşmesi kaynaklı mükerrer kayıtları önler.
  static String slugify(String text) {
    const diacriticsMap = {
      'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae',
      'ç': 'c',
      'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
      'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
      'ñ': 'n',
      'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'œ': 'oe',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
      'ý': 'y', 'ÿ': 'y',
      'ß': 'ss',
      'ğ': 'g', 'ı': 'i', 'ş': 's',
    };

    var result = text.toLowerCase();
    diacriticsMap.forEach((key, value) {
      result = result.replaceAll(key, value);
    });

    return result
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .replaceAll(RegExp(r'[\s-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '')
        .trim();
  }

  static String normalizeWikimediaFilePathUrl(String rawUrl, {int width = 2560}) {
    var url = rawUrl.trim();
    if (url.startsWith('http://')) {
      url = 'https://${url.substring(7)}';
    }
    if (!url.contains('?')) {
      url = '$url?width=$width';
    }
    return url;
  }

  static String buildWikidataMuseumQuery(ClassicalMuseumCollection museum) {
    if (museum.fixedArtistQid != null) {
      return '''
SELECT DISTINCT ?itemLabel (YEAR(?inception) AS ?year) ?image ?w ?h ?sitelinks WHERE {
  ?item wdt:P170 wd:${museum.fixedArtistQid} ;
        wdt:P195 wd:${museum.qid} ;
        wdt:P31 wd:Q3305213 ;
        wdt:P18 ?image ;
        wdt:P2049 ?w ;
        wdt:P2048 ?h ;
        wikibase:sitelinks ?sitelinks .
  FILTER(?sitelinks >= ${museum.minSitelinks})
  FILTER(?h > 0 && (?w / ?h) >= 1.45 && (?w / ?h) <= 2.10)
  OPTIONAL { ?item wdt:P571 ?inception . FILTER(YEAR(?inception) <= 1944) }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en,no,de". }
}
LIMIT 80
''';
    }

    return '''
SELECT DISTINCT ?artistLabel ?itemLabel (YEAR(?inception) AS ?year) ?image ?w ?h ?sitelinks WHERE {
  ?item wdt:P195 wd:${museum.qid} ;
        wdt:P31 wd:Q3305213 ;
        wdt:P18 ?image ;
        wdt:P170 ?artist ;
        wdt:P2049 ?w ;
        wdt:P2048 ?h ;
        wikibase:sitelinks ?sitelinks .
  FILTER(?sitelinks >= ${museum.minSitelinks})
  FILTER(?h > 0 && (?w / ?h) >= 1.45 && (?w / ?h) <= 2.10)
  ?item wdt:P186 wd:Q296955 .
  ?artist wdt:P570 ?death .
  FILTER(YEAR(?death) <= 1954)
  OPTIONAL { ?item wdt:P571 ?inception . FILTER(YEAR(?inception) <= YEAR(?death)) }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en,fr,de,es,it,nl,no". }
}
LIMIT 80
''';
  }

  static String buildWikidataNudeQuery({int minSitelinks = 4}) => '''
SELECT DISTINCT ?artistLabel ?itemLabel ?museumLabel (YEAR(?inception) AS ?year) ?image ?w ?h ?sitelinks WHERE {
  ?item wdt:P136 wd:Q40446 ;
        wdt:P31 wd:Q3305213 ;
        wdt:P186 wd:Q296955 ;
        wdt:P18 ?image ;
        wdt:P170 ?artist ;
        wdt:P2049 ?w ;
        wdt:P2048 ?h ;
        wikibase:sitelinks ?sitelinks .
  FILTER(?sitelinks >= $minSitelinks)
  FILTER(?h > 0 && (?w / ?h) >= 1.45 && (?w / ?h) <= 2.10)
  ?artist wdt:P570 ?death .
  FILTER(YEAR(?death) <= 1954)
  OPTIONAL { ?item wdt:P195 ?museum . }
  OPTIONAL { ?item wdt:P571 ?inception . FILTER(YEAR(?inception) <= YEAR(?death)) }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en,fr,de,es,it,nl". }
}
LIMIT 120
''';

  static bool _isRejectedArtistName(String artistLower) =>
      artistLower.contains('unknown') ||
      artistLower.contains('anonymous') ||
      artistLower.contains('anonym') ||
      artistLower.contains('unidentified') ||
      artistLower.contains('master artist') ||
      artistLower.contains('workshop of') ||
      artistLower.contains('circle of') ||
      artistLower.contains('school of') ||
      artistLower.contains('follower of') ||
      artistLower.startsWith('after ');

  Future<Artwork?> fetchClassicalNudeMasterpiece({
    List<String> excludeIds = const [],
  }) async {
    await init();

    const rejectedKeywords = [
      'sketch',
      'draft',
      'drawing',
      'frame',
      'scroll',
      'fragment',
      'mural',
      'cassone',
      'icon',
      'triptych',
      'diptych',
      'polyptych',
      'altarpiece',
      'detail',
      'study',
      'verso',
      'recto',
      'cupid',
      'chicos',
      'boy',
      'child',
      'infant',
      'putti',
      'cherub',
      'drunkenness',
      'img ',
      'img_',
      'dsc',
    ];
    final qidPattern = RegExp(r'^Q\d+$');

    if (_nudeCandidatesCache == null) {
      try {
        final uri = Uri.https('query.wikidata.org', '/sparql', {
          'query': buildWikidataNudeQuery(),
        });
        final response = await http.get(
          uri,
          headers: {
            'User-Agent': _defaultHttpHeaders['User-Agent']!,
            'Accept': 'application/sparql-results+json',
          },
        ).timeout(const Duration(seconds: 20));

        if (response.statusCode != 200) return null;

        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final bindings = ((decoded['results'] as Map<String, dynamic>?)?[
                    'bindings'] as List<dynamic>?) ??
            const [];

        final rawRows = <({
          int sitelinks,
          String artist,
          String title,
          String museum,
          String year,
          String image,
        })>[];
        for (final raw in bindings) {
          final row = raw as Map<String, dynamic>;
          final artist =
              (row['artistLabel'] as Map<String, dynamic>?)?['value']
                      ?.toString()
                      .trim() ??
                  '';
          final title =
              (row['itemLabel'] as Map<String, dynamic>?)?['value']
                      ?.toString()
                      .trim() ??
                  '';
          final image =
              (row['image'] as Map<String, dynamic>?)?['value']
                      ?.toString()
                      .trim() ??
                  '';
          if (artist.isEmpty || title.isEmpty || image.isEmpty) continue;
          if (qidPattern.hasMatch(artist) || qidPattern.hasMatch(title)) {
            continue;
          }

          var museum =
              (row['museumLabel'] as Map<String, dynamic>?)?['value']
                      ?.toString()
                      .trim() ??
                  '';
          if (museum == 'Department of Paintings of the Louvre') {
            museum = 'Musée du Louvre, Paris';
          } else if (museum.isEmpty || qidPattern.hasMatch(museum)) {
            museum = 'Classical Museum Collection';
          }

          final year =
              (row['year'] as Map<String, dynamic>?)?['value']
                      ?.toString()
                      .trim() ??
                  '';
          final sitelinks = int.tryParse(
                (row['sitelinks'] as Map<String, dynamic>?)?['value']
                        ?.toString() ??
                    '0',
              ) ??
              0;

          rawRows.add((
            sitelinks: sitelinks,
            artist: artist,
            title: title,
            museum: museum,
            year: year,
            image: image,
          ));
        }

        rawRows.sort((a, b) => b.sitelinks.compareTo(a.sitelinks));

        final deduped = <Map<String, String>>[];
        final seenSlugs = <String>{};
        final seenImages = <String>{};
        for (final r in rawRows) {
          final slug = slugify('${r.artist}_${r.title}');
          final normImg = normalizeWikimediaFilePathUrl(r.image, width: 2560);
          if (slug.isEmpty ||
              !seenSlugs.add(slug) ||
              !seenImages.add(normImg)) {
            continue;
          }
          deduped.add({
            'artist': r.artist,
            'title': r.title,
            'museum': r.museum,
            'year': r.year,
            'image': r.image,
          });
        }
        _nudeCandidatesCache = deduped;
      } catch (_) {
        return null;
      }
    }

    final candidates = _nudeCandidatesCache;
    if (candidates == null || candidates.isEmpty) return null;

    final existingArtworks = await loadAllArtworks();
    final existingUrls = existingArtworks
        .map((a) => a.remoteImageUrl)
        .whereType<String>()
        .toSet();

    for (final item in candidates) {
      final artist = item['artist']!;
      final title = item['title']!;
      final museum = item['museum']!;
      final year = item['year']!;
      final rawImage = item['image']!;

      if (artist.length > 70 || title.length > 120) continue;
      if (_isRejectedArtistName(artist.toLowerCase())) continue;
      if (isViolentOrInappropriate(title)) continue;

      final titleLower = title.toLowerCase();
      final imageLower = rawImage.toLowerCase();
      if (rejectedKeywords.any(
        (kw) => titleLower.contains(kw) || imageLower.contains(kw),
      )) {
        continue;
      }
      if (imageLower.endsWith('.svg') ||
          imageLower.endsWith('.pdf') ||
          imageLower.endsWith('.djvu')) {
        continue;
      }

      final slugId = slugify('${artist}_$title');
      if (slugId.isEmpty ||
          slugId.length > 120 ||
          excludeIds.contains(slugId) ||
          excludeIds.contains('local-$slugId')) {
        continue;
      }

      final imgUrl = normalizeWikimediaFilePathUrl(rawImage, width: 2560);
      if (existingUrls.contains(imgUrl)) continue;

      final targetFilePath = p.join(_paintingsDir.path, '$slugId.jpg');
      if (await File(targetFilePath).exists()) continue;

      final file = await _downloadAndValidatePainting(imgUrl, targetFilePath);
      if (file == null) continue;

      final newArt = Artwork(
        id: slugId,
        title: title,
        artist: artist,
        year: year,
        medium: 'Oil on canvas',
        museum: museum,
        localFilePath: targetFilePath,
        remoteImageUrl: imgUrl,
        focalY: _detectAutoFocalY(titleLower),
      );

      await saveArtworkToCatalog(newArt);
      return newArt;
    }

    return null;
  }

  /// Dynamically fetches a brand-new high-resolution Landscape Oil Painting online
  /// from Classical World Museum collections (Louvre, Prado, Kunsthistorisches,
  /// Uffizi, Rijksmuseum, National Gallery, Musée d'Orsay, MUNCH, Van Gogh,
  /// Belvedere), Wikimedia Commons (Google Art Project), SMK Copenhagen (CC0),
  /// Cleveland Museum of Art, Curated World Museums, or The Met.
  Future<Artwork?> fetchRandomOnlineArtwork({List<String> excludeIds = const []}) async {
    await init();

    Artwork? art = await fetchFromClassicalMuseum(excludeIds: excludeIds);
    art ??= await _fetchFromWikimediaGoogleArt(excludeIds);
    art ??= await _fetchFromSmkMuseum(excludeIds);
    art ??= await _fetchFromClevelandMuseum(excludeIds);
    art ??= await _fetchFromCuratedWorldMuseums(excludeIds);
    art ??= await _fetchFromMetMuseum(excludeIds);

    return art;
  }

  Future<Artwork?> fetchFromClassicalMuseum({
    ClassicalMuseumCollection? museum,
    List<String> excludeIds = const [],
  }) async {
    await init();

    const rejectedKeywords = [
      'sketch',
      'draft',
      'drawing',
      'frame',
      'scroll',
      'fragment',
      'mural',
      'cassone',
      'icon',
      'triptych',
      'diptych',
      'polyptych',
      'altarpiece',
      'detail',
      'study',
      'verso',
      'recto',
      'auto-da-fe',
      'img ',
      'img_',
      'dsc',
    ];
    final qidPattern = RegExp(r'^Q\d+$');
    final random = Random();

    final targets = museum != null
        ? [museum]
        : (List<ClassicalMuseumCollection>.from(classicalMuseumCollections)
              ..shuffle(random))
            .take(3)
            .toList();

    for (final m in targets) {
      List<Map<String, String>>? candidates = _museumQueryCache[m.qid];
      if (candidates == null) {
        try {
          final uri = Uri.https('query.wikidata.org', '/sparql', {
            'query': buildWikidataMuseumQuery(m),
          });
          final response = await http.get(
            uri,
            headers: {
              'User-Agent': _defaultHttpHeaders['User-Agent']!,
              'Accept': 'application/sparql-results+json',
            },
          ).timeout(const Duration(seconds: 18));

          if (response.statusCode != 200) continue;

          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          final bindings = ((decoded['results'] as Map<String, dynamic>?)?[
                      'bindings'] as List<dynamic>?) ??
              const [];

          final parsed = <Map<String, String>>[];
          final seenSlug = <String>{};
          for (final raw in bindings) {
            final row = raw as Map<String, dynamic>;
            final title =
                (row['itemLabel'] as Map<String, dynamic>?)?['value']
                        ?.toString()
                        .trim() ??
                    '';
            final artist = m.fixedArtistName ??
                ((row['artistLabel'] as Map<String, dynamic>?)?['value']
                        ?.toString()
                        .trim() ??
                    '');
            final image =
                (row['image'] as Map<String, dynamic>?)?['value']
                        ?.toString()
                        .trim() ??
                    '';
            final year =
                (row['year'] as Map<String, dynamic>?)?['value']
                        ?.toString()
                        .trim() ??
                    '';

            if (artist.isEmpty || title.isEmpty || image.isEmpty) continue;
            final dedupKey = slugify('${artist}_$title');
            if (dedupKey.isEmpty || !seenSlug.add(dedupKey)) continue;

            parsed.add({
              'artist': artist,
              'title': title,
              'year': year,
              'image': image,
            });
          }
          _museumQueryCache[m.qid] = parsed;
          candidates = parsed;
        } catch (_) {
          continue;
        }
      }

      if (candidates.isEmpty) continue;
      final shuffled = List<Map<String, String>>.from(candidates)
        ..shuffle(random);

      for (final item in shuffled) {
        final artist = item['artist']!;
        final title = item['title']!;
        final rawImage = item['image']!;
        final year = item['year']!;

        if (qidPattern.hasMatch(artist) || qidPattern.hasMatch(title)) continue;
        if (artist.length > 70 || title.length > 120) continue;

        final artistLower = artist.toLowerCase();
        if (_isRejectedArtistName(artistLower)) {
          continue;
        }

        if (isViolentOrInappropriate(title)) continue;

        final titleLower = title.toLowerCase();
        final imageLower = rawImage.toLowerCase();
        if (rejectedKeywords.any(
          (kw) => titleLower.contains(kw) || imageLower.contains(kw),
        )) {
          continue;
        }
        if (imageLower.endsWith('.svg') ||
            imageLower.endsWith('.pdf') ||
            imageLower.endsWith('.djvu')) {
          continue;
        }

        final slugId = slugify('${artist}_$title');
        if (slugId.isEmpty ||
            slugId.length > 120 ||
            excludeIds.contains(slugId) ||
            excludeIds.contains('local-$slugId')) {
          continue;
        }

        final targetFilePath = p.join(_paintingsDir.path, '$slugId.jpg');
        if (await File(targetFilePath).exists()) continue;

        final imgUrl = normalizeWikimediaFilePathUrl(rawImage, width: 2560);
        final file = await _downloadAndValidatePainting(imgUrl, targetFilePath);
        if (file == null) continue;

        final newArt = Artwork(
          id: slugId,
          title: title,
          artist: artist,
          year: year,
          medium: 'Oil on canvas',
          museum: m.name,
          localFilePath: targetFilePath,
          remoteImageUrl: imgUrl,
          focalY: _detectAutoFocalY(titleLower),
        );

        await saveArtworkToCatalog(newArt);
        return newArt;
      }
    }
    return null;
  }

  Future<Artwork?> _fetchFromWikimediaGoogleArt(List<String> excludeIds) async {
    const queries = [
      'filetype:bitmap "Google Art Project" "oil on canvas"',
      'filetype:bitmap "Google Art Project" "oil on canvas" landscape',
      'filetype:bitmap "Google Art Project" "oil on canvas" sea OR harbor OR river',
      'filetype:bitmap "Google Art Project" "oil on canvas" mountains OR forest OR valley',
      'filetype:bitmap "Google Art Project" "oil on canvas" sunset OR evening OR winter',
      'filetype:bitmap "Google Art Project" "oil on canvas" venice OR paris OR rome',
      'filetype:bitmap "Google Art Project" "oil on panel"',
    ];
    const rejectedKeywords = [
      'sketch',
      'draft',
      'drawing',
      'frame',
      'scroll',
      'emaki',
      'fan',
      'album',
      'fragment',
      'mural',
      'cassone',
      'icon',
      'triptych',
      'diptych',
      'polyptych',
      'altarpiece',
      'detail',
      'study',
      'verso',
      'recto',
      'photograph',
      'diagram',
      'map',
      'stamp',
      'postcard',
      'sculpture',
      'statue',
      'inscribed',
      'img ',
      'img_',
      'dsc',
      'pxl_',
    ];

    final random = Random();
    final shuffledQueries = List<String>.from(queries)..shuffle(random);

    for (final query in shuffledQueries.take(3)) {
      try {
        final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
          'action': 'query',
          'generator': 'search',
          'gsrsearch': query,
          'gsrnamespace': '6',
          'gsrlimit': '40',
          'gsroffset': '${random.nextInt(200)}',
          'prop': 'imageinfo',
          'iiprop': 'url|size|mime|extmetadata',
          'iiurlwidth': '2560',
          'format': 'json',
        });

        final response = await http
            .get(uri, headers: _defaultHttpHeaders)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) continue;

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final pagesMap =
            (data['query'] as Map<String, dynamic>?)?['pages']
                as Map<String, dynamic>?;
        if (pagesMap == null || pagesMap.isEmpty) continue;

        final pages = pagesMap.values.toList()..shuffle(random);
        for (final rawPage in pages) {
          final page = rawPage as Map<String, dynamic>;
          final imageInfoList = page['imageinfo'] as List<dynamic>?;
          if (imageInfoList == null || imageInfoList.isEmpty) continue;
          final ii = imageInfoList[0] as Map<String, dynamic>;

          if (ii['mime']?.toString() != 'image/jpeg') continue;
          final w = (ii['width'] as num?)?.toDouble() ?? 0;
          final h = (ii['height'] as num?)?.toDouble() ?? 0;
          if (h < 800 || w <= 0) continue;
          final ratio = w / h;
          if (ratio < 1.45 || ratio > 2.10) continue;

          final thumbUrl = ii['thumburl']?.toString();
          final thumbH = (ii['thumbheight'] as num?)?.toDouble() ?? 0;
          final origUrl = ii['url']?.toString();
          final imgUrl =
              (thumbUrl != null && thumbUrl.isNotEmpty && thumbH >= 800)
                  ? thumbUrl
                  : origUrl;
          if (imgUrl == null || imgUrl.isEmpty) continue;

          final meta = ii['extmetadata'] as Map<String, dynamic>? ?? const {};
          final license = sanitizeMetadataText(
            (meta['LicenseShortName'] as Map<String, dynamic>?)?['value']
                    ?.toString() ??
                '',
          ).toLowerCase();
          if (!license.contains('public domain') &&
              !license.contains('cc0') &&
              !license.contains('pd')) {
            continue;
          }

          final artist = sanitizeArtistName(
            (meta['Artist'] as Map<String, dynamic>?)?['value']?.toString() ??
                '',
          );
          final artistLower = artist.toLowerCase();
          if (artist.isEmpty ||
              artist.length > 70 ||
              artistLower.contains('unknown') ||
              artistLower.contains('anonymous') ||
              artistLower.contains('anonym') ||
              artistLower.contains('unidentified') ||
              artistLower.contains('master artist') ||
              artistLower.contains('workshop of') ||
              artistLower.contains('circle of') ||
              artistLower.contains('school of') ||
              artistLower.startsWith('after ') ||
              artistLower.contains('follower of')) {
            continue;
          }

          var title = sanitizeMetadataText(
            (meta['ObjectName'] as Map<String, dynamic>?)?['value']
                    ?.toString() ??
                '',
          );
          final filePageTitle = page['title']?.toString() ?? '';
          if (title.isEmpty ||
              title.length > 110 ||
              title.contains('German:') ||
              title.contains('French:') ||
              title.contains('Dutch:')) {
            var fallback = filePageTitle
                .replaceFirst(RegExp(r'^File:', caseSensitive: false), '')
                .replaceFirst(
                  RegExp(r'\.(?:jpe?g|png)$', caseSensitive: false),
                  '',
                )
                .replaceFirst(
                  RegExp(
                    r'\s*[-–—]?\s*Google (?:Art Project|Cultural Institute).*$',
                    caseSensitive: false,
                  ),
                  '',
                )
                .replaceAll('_', ' ')
                .trim();
            final lowerFallback = fallback.toLowerCase();
            final lowerArtist = artist.toLowerCase();
            for (final sep in const [' - ', ' – ', ' — ']) {
              if (lowerFallback.startsWith('$lowerArtist$sep')) {
                fallback = fallback
                    .substring(artist.length + sep.length)
                    .trim();
                break;
              }
              if (lowerFallback.endsWith('$sep$lowerArtist')) {
                fallback = fallback
                    .substring(0, fallback.length - artist.length - sep.length)
                    .trim();
                break;
              }
            }
            title = fallback;
          }
          if (title.isEmpty || title.length > 110) continue;

          final desc = sanitizeMetadataText(
            (meta['ImageDescription'] as Map<String, dynamic>?)?['value']
                    ?.toString() ??
                '',
          );
          if (isViolentOrInappropriate(title, desc)) continue;

          final titleLower = title.toLowerCase();
          final fileTitleLower = filePageTitle.toLowerCase();
          if (rejectedKeywords.any(
            (kw) => titleLower.contains(kw) || fileTitleLower.contains(kw),
          )) {
            continue;
          }

          var year = sanitizeMetadataText(
            (meta['DateTimeOriginal'] as Map<String, dynamic>?)?['value']
                    ?.toString() ??
                '',
          );
          if (year.length > 30) {
            final yearMatch =
                RegExp(r'\b(1[4-9]\d{2}|20\d{2})\b').firstMatch(year);
            year = yearMatch?.group(1) ?? '';
          }

          final slugId = slugify('${artist}_$title');
          if (slugId.isEmpty ||
              slugId.length > 120 ||
              excludeIds.contains(slugId) ||
              excludeIds.contains('local-$slugId')) {
            continue;
          }

          final targetFilePath = p.join(_paintingsDir.path, '$slugId.jpg');
          if (await File(targetFilePath).exists()) continue;

          final file = await _downloadAndValidatePainting(imgUrl, targetFilePath);
          if (file == null) continue;

          final newArt = Artwork(
            id: slugId,
            title: title,
            artist: artist,
            year: year,
            medium: 'Oil on canvas',
            museum: 'Google Arts & Culture / Wikimedia Commons',
            localFilePath: targetFilePath,
            remoteImageUrl: imgUrl,
            focalY: _detectAutoFocalY(titleLower),
          );

          await saveArtworkToCatalog(newArt);
          return newArt;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Artwork?> _fetchFromSmkMuseum(List<String> excludeIds) async {
    const rejectedKeywords = [
      'sketch',
      'skitse',
      'study',
      'studie',
      'frame',
      'fragment',
      'altarpiece',
      'altertavle',
      'triptych',
      'draft',
      'drawing',
    ];
    final random = Random();

    for (int attempt = 0; attempt < 4; attempt++) {
      try {
        final offset = random.nextInt(4500);
        final uri = Uri.parse(
          'https://api.smk.dk/api/v1/art/search/?keys=*&filters=[public_domain:true],[has_image:true],[object_names:maleri]&rows=35&offset=$offset',
        );
        final response = await http
            .get(uri, headers: _defaultHttpHeaders)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) continue;

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final items = List<dynamic>.from(data['items'] as List<dynamic>? ?? []);
        items.shuffle(random);

        for (final rawItem in items) {
          final item = rawItem as Map<String, dynamic>;
          final w = (item['image_width'] as num?)?.toDouble() ?? 0;
          final h = (item['image_height'] as num?)?.toDouble() ?? 0;
          if (h < 800 || w <= 0) continue;
          final ratio = w / h;
          if (ratio < 1.45 || ratio > 2.10) continue;

          final techLower = (item['techniques'] as List<dynamic>? ?? [])
              .map((t) => t.toString())
              .join(' ')
              .toLowerCase();
          if (!techLower.contains('olie') && !techLower.contains('oil')) {
            continue;
          }
          if (techLower.contains('triptych') ||
              techLower.contains('fresco') ||
              techLower.contains('frame') ||
              techLower.contains('ramme')) {
            continue;
          }

          final artist =
              (item['artist'] as List<dynamic>?)?.firstOrNull?.toString().trim() ??
                  '';
          final artistLower = artist.toLowerCase();
          if (artist.isEmpty ||
              artistLower.contains('unknown') ||
              artistLower.contains('anonym') ||
              artistLower.contains('ubekendt')) {
            continue;
          }

          final titleEntries = (item['titles'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .toList();
          String title = '';
          for (final t in titleEntries) {
            if (t['language']?.toString().toLowerCase() == 'engelsk' &&
                (t['title']?.toString().trim().isNotEmpty ?? false)) {
              title = t['title'].toString().trim();
              break;
            }
          }
          if (title.isEmpty && titleEntries.isNotEmpty) {
            title = titleEntries.first['title']?.toString().trim() ?? '';
          }
          if (title.isEmpty || isViolentOrInappropriate(title)) continue;

          final titleLower = title.toLowerCase();
          if (rejectedKeywords.any((kw) => titleLower.contains(kw))) {
            continue;
          }

          final prodDate = (item['production_date'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .firstOrNull;
          final year = prodDate?['period']?.toString().trim() ?? '';

          final thumb = item['image_thumbnail']?.toString() ?? '';
          if (thumb.isEmpty) continue;
          final imgUrl = thumb.replaceFirst(RegExp(r'/!\d+,/'), '/!2560,/');

          final slugId = slugify('${artist}_$title');
          if (slugId.isEmpty ||
              slugId.length > 120 ||
              excludeIds.contains(slugId) ||
              excludeIds.contains('local-$slugId')) {
            continue;
          }

          final targetFilePath = p.join(_paintingsDir.path, '$slugId.jpg');
          if (await File(targetFilePath).exists()) continue;

          final file = await _downloadAndValidatePainting(imgUrl, targetFilePath);
          if (file == null) continue;

          final newArt = Artwork(
            id: slugId,
            title: title,
            artist: artist,
            year: year,
            medium: 'Oil on canvas',
            museum: 'Statens Museum for Kunst (SMK), Copenhagen',
            localFilePath: targetFilePath,
            remoteImageUrl: imgUrl,
            focalY: _detectAutoFocalY(titleLower),
          );

          await saveArtworkToCatalog(newArt);
          return newArt;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Artwork?> _fetchFromCuratedWorldMuseums(List<String> excludeIds) async {
    final random = Random();
    final available = curatedMuseumPool.where((item) {
      final title = item['title'] ?? '';
      if (isViolentOrInappropriate(title)) return false;

      final idStr = slugify('${item['artist']}_$title');
      final targetPath = p.join(_paintingsDir.path, '$idStr.jpg');
      final mediumLower = (item['medium'] ?? '').toLowerCase();
      return mediumLower.contains('oil') &&
          !excludeIds.contains(item['id']) &&
          !excludeIds.contains(idStr) &&
          !excludeIds.contains('local-$idStr') &&
          !File(targetPath).existsSync();
    }).toList();
    if (available.isEmpty) return null;

    final selected = available[random.nextInt(available.length)];
    final title = selected['title']!;
    final artist = selected['artist']!;
    final idStr = slugify('${artist}_$title');
    final targetFilePath = p.join(_paintingsDir.path, '$idStr.jpg');

    try {
      final file = await _downloadAndValidatePainting(
        selected['url']!,
        targetFilePath,
      );
      if (file == null) return null;

      final newArt = Artwork(
        id: idStr,
        title: title,
        artist: artist,
        year: selected['year']!,
        medium: selected['medium']!,
        museum: selected['museum']!,
        localFilePath: targetFilePath,
        remoteImageUrl: selected['url'],
      );

      await saveArtworkToCatalog(newArt);
      return newArt;
    } catch (_) {}
    return null;
  }

  Future<Artwork?> _fetchFromClevelandMuseum(List<String> excludeIds) async {
    final random = Random();

    // 866 adet CC0 yağlıboya tablo havuzunda en fazla 6 farklı sayfa (35'erli) dene
    for (int attempt = 0; attempt < 6; attempt++) {
      try {
        final skip = random.nextInt(800);
        final url = Uri.parse(
          'https://openaccess-api.clevelandart.org/api/artworks/?has_image=1&type=Painting&q=oil&cc0=1&skip=$skip&limit=35',
        );
        final response = await http.get(
          url,
          headers: {
            'User-Agent':
                'TheFrameScreensaver/1.0 (Linux; x86_64; contact: art-screensaver@local.org)',
          },
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode != 200) continue;
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final items = List<dynamic>.from(data['data'] as List<dynamic>? ?? []);
        items.shuffle(random);

        for (final item in items) {
          final images = item['images'] as Map<String, dynamic>?;
          if (images == null) continue;

          final web = images['web'] as Map<String, dynamic>?;
          final printImg = images['print'] as Map<String, dynamic>?;
          final imgObj = printImg ?? web;
          if (imgObj == null) continue;

          final widthStr = imgObj['width']?.toString() ?? '0';
          final heightStr = imgObj['height']?.toString() ?? '0';
          final w = double.tryParse(widthStr) ?? 0;
          final h = double.tryParse(heightStr) ?? 0;
          if (h < 800) continue;
          final ratio = w / h;
          // İndirmeden önce MSI 27" PRO MP275Q (16:9 = 1.78) oranına uyum kontrolü:
          // Yalnızca 1.45 - 2.10 arasındaki geniş yatay (3:2, 16:10, 16:9) tablolar indirilir!
          if (ratio < 1.45 || ratio > 2.10) continue;

          final technique = item['technique']?.toString() ?? '';
          final techLower = technique.toLowerCase();
          // Yalnızca gerçek yağlıboya (oil on canvas / panel / fabric / wood) eserleri kabul et
          if (!techLower.contains('oil')) continue;
          if (techLower.contains('clamshell') ||
              techLower.contains('mural') ||
              techLower.contains('fresco') ||
              techLower.contains('silk') ||
              techLower.contains('triptych') ||
              techLower.contains('tabernacle')) {
            continue;
          }

          final title = item['title']?.toString() ?? 'Masterpiece';
          final titleLower = title.toLowerCase();
          final desc = item['description']?.toString() ?? '';
          final typeLower = (item['type']?.toString() ?? '').toLowerCase();

          // 1. Şiddet ve dehşet temalarını ele
          if (isViolentOrInappropriate(title, desc)) {
            continue;
          }

          // 2. Çerçeveli gelen, taslak (sketch/study) veya çerçeve kalıntıları içeren eserleri ele
          if (titleLower.contains('sketch') ||
              titleLower.contains('draft') ||
              titleLower.contains('drawing') ||
              titleLower.contains('frame') ||
              titleLower.contains('scroll') ||
              titleLower.contains('emaki') ||
              titleLower.contains('fan') ||
              titleLower.contains('album') ||
              titleLower.contains('fragment') ||
              titleLower.contains('mural') ||
              titleLower.contains('cassone') ||
              titleLower.contains('icon') ||
              techLower.contains('frame') ||
              typeLower.contains('scroll')) {
            continue;
          }

          final imgUrl = imgObj['url']?.toString();
          if (imgUrl == null || imgUrl.isEmpty) continue;

          final creators = item['creators'] as List<dynamic>?;
          String artist = '';
          if (creators != null && creators.isNotEmpty) {
            final descArtist = creators[0]['description']?.toString() ?? '';
            final parenIdx = descArtist.indexOf('(');
            artist = (parenIdx > 0 ? descArtist.substring(0, parenIdx) : descArtist).trim();
          }
          // Anonim / bilinmeyen ("Master Artist" vb.) eserleri atla, gerçek ressamları tercih et
          if (artist.isEmpty ||
              artist.toLowerCase() == 'master artist' ||
              artist.toLowerCase().contains('unknown') ||
              artist.toLowerCase().contains('anonymous')) {
            continue;
          }

          final slugId = slugify('${artist}_$title');
          if (slugId.isEmpty ||
              excludeIds.contains(slugId) ||
              excludeIds.contains('local-$slugId')) {
            continue;
          }

          final targetFilePath = p.join(_paintingsDir.path, '$slugId.jpg');
          // Zaten indirilmişse atla ve gerçekten YENİ bir eser bul
          if (await File(targetFilePath).exists()) {
            continue;
          }

          final file = await _downloadAndValidatePainting(imgUrl, targetFilePath);
          if (file == null) continue;

          final newArt = Artwork(
            id: slugId,
            title: title,
            artist: artist,
            year: item['creation_date']?.toString() ?? '',
            medium: technique,
            museum: 'The Cleveland Museum of Art',
            localFilePath: targetFilePath,
            remoteImageUrl: imgUrl,
            focalY: _detectAutoFocalY(titleLower),
          );

          await saveArtworkToCatalog(newArt);
          return newArt;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Artwork?> _fetchFromMetMuseum(List<String> excludeIds) async {
    try {
      final random = Random();
      final objectId =
          curatedLandscapeMetIds[random.nextInt(curatedLandscapeMetIds.length)];

      final url = Uri.parse(
          'https://collectionapi.metmuseum.org/public/collection/v1/objects/$objectId');
      final response = await http
          .get(url, headers: {'User-Agent': 'TheFrameScreensaver/1.0'})
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final primaryImage = data['primaryImage'] as String?;
        if (primaryImage != null && primaryImage.isNotEmpty) {
          final title = data['title'] as String? ?? 'Untitled';
          if (isViolentOrInappropriate(title)) return null;

          final artist = data['artistDisplayName'] as String? ?? 'Master Artist';
          final slugId = slugify('${artist}_$title');
          final idStr = slugId.isNotEmpty ? slugId : 'artwork_$objectId';
          if (excludeIds.contains(idStr) ||
              excludeIds.contains('local-$idStr')) {
            return null;
          }

          final targetFilePath = p.join(_paintingsDir.path, '$idStr.jpg');

          if (await File(targetFilePath).exists()) {
            return null;
          }

          final file = await _downloadAndValidatePainting(
            primaryImage,
            targetFilePath,
          );
          if (file == null) return null;

          final newArt = Artwork(
            id: idStr,
            title: title,
            artist: artist,
            year: data['objectDate'] as String? ?? '',
            medium: data['medium'] as String? ?? 'Oil on canvas',
            museum: data['repository'] as String? ?? 'The Met, New York',
            localFilePath: targetFilePath,
            remoteImageUrl: primaryImage,
          );

          await saveArtworkToCatalog(newArt);
          return newArt;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveArtworkToCatalog(Artwork art) async {
    await init();
    final targetFileName =
        art.localFilePath != null ? p.basename(art.localFilePath!) : null;
    final all = await _loadAllArtworks(
      skipAutoRegisterFileName: targetFileName,
    );

    if (targetFileName != null) {
      final existingIdx = all.indexWhere(
        (a) =>
            a.localFilePath != null &&
            p.basename(a.localFilePath!) == targetFileName,
      );
      if (existingIdx != -1) {
        if (_isGenericLocalArchive(all[existingIdx]) &&
            !_isGenericLocalArchive(art)) {
          all[existingIdx] = art;
          await _writeCatalogAtomically(all);
        }
        return;
      }
    }

    final normArtistTitle = '${slugify(art.artist)}_${slugify(art.title)}';
    final alreadyExists = all.any((a) {
      if (a.id == art.id) return true;
      if (art.remoteImageUrl != null &&
          a.remoteImageUrl == art.remoteImageUrl) {
        return true;
      }
      final existingNorm = '${slugify(a.artist)}_${slugify(a.title)}';
      return existingNorm == normArtistTitle;
    });

    if (!alreadyExists) {
      all.add(art);
      await _writeCatalogAtomically(all);
    }
  }
}
