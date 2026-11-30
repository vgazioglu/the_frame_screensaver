import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/models/artwork.dart';
import '../../core/models/frame_settings.dart';
import '../../data/artwork_repository.dart';

class ScreensaverController extends ChangeNotifier {
  final ArtworkRepository _repository;
  final int maxHistoryCapacity;
  final Random _random;

  List<Artwork> _artworks = [...ArtworkRepository.bundledMasterpieces];
  int _currentIndex = 0;
  final List<int> _history = [];
  final Set<String> _shownArtworkIds = <String>{};
  final List<String> _playQueue = <String>[];
  List<String> _lastCompletedCycleOrder = <String>[];
  final List<String> _currentCycleOrder = <String>[];
  FrameSettings _settings = const FrameSettings();
  bool _isLoading = true;
  bool _isFetchingOnline = false;
  String? _statusMessage;
  Timer? _cycleTimer;

  ScreensaverController({
    ArtworkRepository? repository,
    this.maxHistoryCapacity = 1000,
    Random? random,
  })  : _repository = repository ?? ArtworkRepository(),
        _random = random ?? Random.secure();

  List<Artwork> get artworks => _artworks;
  int get currentIndex => _currentIndex;
  Artwork get currentArtwork => _artworks.isNotEmpty
      ? _artworks[_currentIndex]
      : ArtworkRepository.bundledMasterpieces.first;
  FrameSettings get settings => _settings;
  bool get isLoading => _isLoading;
  bool get isFetchingOnline => _isFetchingOnline;
  String? get statusMessage => _statusMessage;
  Set<String> get shownArtworkIds => Set.unmodifiable(_shownArtworkIds);
  List<String> get playQueue => List.unmodifiable(_playQueue);
  int get unseenCount =>
      _artworks.where((a) => !_shownArtworkIds.contains(a.id)).length;
  int get unseenInSessionCount => unseenCount;

  static bool _listsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _rebuildPlayQueue(List<Artwork> candidates, {String? avoidFirstId}) {
    final ids = candidates.map((a) => a.id).toList();
    ids.shuffle(_random);

    final previousOrder = _lastCompletedCycleOrder.length == ids.length
        ? _lastCompletedCycleOrder
        : (avoidFirstId != null
            ? _lastCompletedCycleOrder
                .where((id) => id != avoidFirstId)
                .toList()
            : const <String>[]);
    if (ids.length >= 3 && previousOrder.length == ids.length) {
      for (int attempt = 0; attempt < 5; attempt++) {
        if (!_listsEqual(ids, previousOrder)) break;
        ids.shuffle(_random);
      }
    }

    if (ids.length > 1 && avoidFirstId != null && ids.first == avoidFirstId) {
      final swapIdx = 1 + _random.nextInt(ids.length - 1);
      final tmp = ids[0];
      ids[0] = ids[swapIdx];
      ids[swapIdx] = tmp;
    }

    _playQueue
      ..clear()
      ..addAll(ids);
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    bool historyPruned = false;
    try {
      _settings = await _repository.loadSettings();
      final loaded = await _repository.loadAllArtworks();
      if (loaded.isNotEmpty) {
        _artworks = loaded;
      }

      final savedHistory = await _repository.loadShownHistory();
      final validIds = _artworks.map((a) => a.id).toSet();
      final prunedHistory = savedHistory.where(validIds.contains).toList();
      historyPruned = prunedHistory.length != savedHistory.length;

      _shownArtworkIds
        ..clear()
        ..addAll(prunedHistory);

      // Kapasite sınırını aştıysa en eski kayıtları FIFO ile çıkar (tüm geçmişi silme)
      while (_shownArtworkIds.length > maxHistoryCapacity &&
          maxHistoryCapacity > 0) {
        _shownArtworkIds.remove(_shownArtworkIds.first);
      }
    } catch (_) {
      _artworks = [...ArtworkRepository.bundledMasterpieces];
    } finally {
      _isLoading = false;

      // 1. Birinci resmi daha önce gösterilmemiş olanlar arasından taze rastgele sırayla seç:
      if (_artworks.isNotEmpty) {
        var unvisited =
            _artworks.where((a) => !_shownArtworkIds.contains(a.id)).toList();
        String? avoidFirstId;
        if (unvisited.isEmpty) {
          // Tüm eserler daha önce gösterilmiş; döngüyü sıfırla ama bir önceki oturumda
          // en son gösterilen eseri hariç tutarak peş peşe tekrarı önle.
          avoidFirstId =
              _shownArtworkIds.isNotEmpty ? _shownArtworkIds.last : null;
          _shownArtworkIds.clear();
          if (_artworks.length > 1 &&
              avoidFirstId != null &&
              _artworks.any((a) => a.id == avoidFirstId)) {
            _shownArtworkIds.add(avoidFirstId);
          }
          unvisited =
              _artworks.where((a) => !_shownArtworkIds.contains(a.id)).toList();
          if (unvisited.isEmpty) {
            unvisited = _artworks;
          }
        }

        _rebuildPlayQueue(unvisited, avoidFirstId: avoidFirstId);
        final initialId = _playQueue.removeAt(0);
        final idx = _artworks.indexWhere((a) => a.id == initialId);
        _currentIndex = idx >= 0 ? idx : 0;
        _currentCycleOrder
          ..clear()
          ..add(currentArtwork.id);
        await _recordArtworkShown(currentArtwork.id);
      } else if (historyPruned) {
        await _repository.saveShownHistory(_shownArtworkIds.toList());
      }

      notifyListeners();
      _startAutoCycleTimer();
    }
  }

  Future<void> _recordArtworkShown(String id) async {
    _shownArtworkIds.remove(id);
    _shownArtworkIds.add(id);
    while (_shownArtworkIds.length > maxHistoryCapacity && maxHistoryCapacity > 0) {
      _shownArtworkIds.remove(_shownArtworkIds.first);
    }
    await _repository.saveShownHistory(_shownArtworkIds.toList());
  }

  /// Gösterim geçmişini temizler ve diski sıfırlar
  Future<void> clearHistory() async {
    _shownArtworkIds.clear();
    _playQueue.clear();
    _currentCycleOrder.clear();
    _lastCompletedCycleOrder = <String>[];
    await _repository.clearShownHistory();
    notifyListeners();
  }

  void _startAutoCycleTimer() {
    _cycleTimer?.cancel();
    _cycleTimer = Timer.periodic(
      Duration(seconds: _settings.autoCycleSeconds),
      (_) => nextArtwork(),
    );
  }

  void updateSettings(FrameSettings newSettings) {
    final timerChanged = _settings.autoCycleSeconds != newSettings.autoCycleSeconds;
    _settings = newSettings;
    if (timerChanged) {
      _startAutoCycleTimer();
    }
    notifyListeners();
    _repository.saveSettings(_settings);
  }

  /// Her geçişte karıştırılmış gösterim kuyruğundan sıradaki tabloyu seçer;
  /// döngü tamamlandığında bir önceki sırayı tekrarlamayan yeni bir rastgele sıra oluşturur.
  void nextArtwork({bool random = true}) {
    if (_artworks.isEmpty) return;

    _history.add(_currentIndex);
    if (_history.length > 50) _history.removeAt(0);

    final validIds = _artworks.map((a) => a.id).toSet();
    _playQueue.removeWhere(
      (id) => !validIds.contains(id) || _shownArtworkIds.contains(id),
    );

    if (!random) {
      var unvisited =
          _artworks.where((a) => !_shownArtworkIds.contains(a.id)).toList();
      if (unvisited.isEmpty) {
        _lastCompletedCycleOrder = List<String>.from(_currentCycleOrder);
        _currentCycleOrder.clear();
        _shownArtworkIds.clear();
        if (_artworks.length > 1) {
          _shownArtworkIds.add(currentArtwork.id);
        }
        unvisited =
            _artworks.where((a) => !_shownArtworkIds.contains(a.id)).toList();
        if (unvisited.isEmpty) {
          unvisited = _artworks;
        }
      }
      final nextArt = unvisited.first;
      _playQueue.remove(nextArt.id);
      final idx = _artworks.indexOf(nextArt);
      _currentIndex = idx >= 0 ? idx : 0;
    } else {
      if (_playQueue.isEmpty) {
        var unvisited =
            _artworks.where((a) => !_shownArtworkIds.contains(a.id)).toList();
        if (unvisited.isNotEmpty) {
          _rebuildPlayQueue(unvisited, avoidFirstId: currentArtwork.id);
        } else {
          _lastCompletedCycleOrder = List<String>.from(_currentCycleOrder);
          _currentCycleOrder.clear();
          _shownArtworkIds.clear();
          if (_artworks.length > 1) {
            _shownArtworkIds.add(currentArtwork.id);
          }
          unvisited =
              _artworks.where((a) => !_shownArtworkIds.contains(a.id)).toList();
          if (unvisited.isEmpty) {
            unvisited = _artworks;
          }
          _rebuildPlayQueue(unvisited, avoidFirstId: currentArtwork.id);
        }
      }
      final nextId = _playQueue.removeAt(0);
      final idx = _artworks.indexWhere((a) => a.id == nextId);
      _currentIndex = idx >= 0 ? idx : 0;
    }

    _currentCycleOrder.add(currentArtwork.id);
    _recordArtworkShown(currentArtwork.id);
    notifyListeners();
  }

  /// Önceki tabloya (geçmişe) döner
  void previousArtwork() {
    if (_artworks.isEmpty) return;

    if (_history.isNotEmpty) {
      _currentIndex = _history.removeLast();
    } else {
      _currentIndex = (_currentIndex - 1 + _artworks.length) % _artworks.length;
    }

    notifyListeners();
  }

  /// Manuel olarak 'N' tuşu veya menü butonu ile yeni online 4K şaheser indirir
  Future<void> fetchNextOnlinePainting() async {
    if (_isFetchingOnline) return;

    _isFetchingOnline = true;
    _statusMessage = '🏛️ Yeni 4K yağlıboya şaheser indiriliyor...';
    notifyListeners();

    try {
      final currentIds = _artworks.map((a) => a.id).toList();
      final newArt = await _repository.fetchRandomOnlineArtwork(excludeIds: currentIds);

      if (newArt != null) {
        _history.add(_currentIndex);
        _playQueue.remove(newArt.id);
        final idx = _artworks.indexWhere((a) => a.id == newArt.id);
        if (idx == -1) {
          _artworks.add(newArt);
          _currentIndex = _artworks.length - 1;
        } else {
          _currentIndex = idx;
        }
        _recordArtworkShown(newArt.id);
        _statusMessage = '✅ Yeni Eser İndirildi: ${newArt.title} (${newArt.artist})';
      } else {
        nextArtwork();
        _statusMessage = '⚠️ Sunucu yanıt vermedi, arşivden gösteriliyor';
      }
    } catch (_) {
      nextArtwork();
      _statusMessage = '⚠️ İndirme hatası, arşivden gösteriliyor';
    } finally {
      _isFetchingOnline = false;
      notifyListeners();

      Timer(const Duration(seconds: 4), () {
        _statusMessage = null;
        notifyListeners();
      });
    }
  }

  void toggleFitMode() {
    final next = _settings.fitMode == ArtworkFitMode.samsungNoMat
        ? ArtworkFitMode.smartMat
        : ArtworkFitMode.samsungNoMat;
    updateSettings(_settings.copyWith(fitMode: next));
    _statusMessage = '📺 ${next.displayName}';
    notifyListeners();
    Timer(const Duration(seconds: 3), () {
      if (_statusMessage?.startsWith('📺') ?? false) {
        _statusMessage = null;
        notifyListeners();
      }
    });
  }

  void cycleFrameStyle() {
    final values = FrameBezelStyle.values;
    final nextIndex = (_settings.bezelStyle.index + 1) % values.length;
    updateSettings(_settings.copyWith(bezelStyle: values[nextIndex]));
  }

  void cycleMatStyle() {
    final values = PassepartoutStyle.values;
    final nextIndex = (_settings.matStyle.index + 1) % values.length;
    updateSettings(_settings.copyWith(matStyle: values[nextIndex]));
  }

  void togglePlaque() {
    updateSettings(_settings.copyWith(
      showMuseumPlaque: !_settings.showMuseumPlaque,
    ));
  }

  void toggleCanvasTexture() {
    updateSettings(_settings.copyWith(
      enableCanvasTexture: !_settings.enableCanvasTexture,
    ));
  }

  void _showTransientStatus(String msg) {
    _statusMessage = msg;
    notifyListeners();
    Timer(const Duration(seconds: 3), () {
      if (_statusMessage == msg) {
        _statusMessage = null;
        notifyListeners();
      }
    });
  }

  void toggleAmbientDimming() {
    updateSettings(_settings.copyWith(
      enableAmbientDimming: !_settings.enableAmbientDimming,
    ));
    _showTransientStatus(
      _settings.enableAmbientDimming
          ? '🖼️ Samsung The Frame Arka Işık Kısma: Açık'
          : '☀️ Tam Dijital Monitör Parlaklığı: Açık',
    );
  }

  void cycleBacklightBrightness() {
    // 0.85 -> 0.72 -> 1.00 -> 0.85
    final current = _settings.matteDimmingFactor;
    final double next;
    final String label;
    if (current > 0.95) {
      next = 0.85;
      label = '🖼️ The Frame Mat Tuval Işığı (%85 - Doğal Galeri)';
    } else if (current > 0.78) {
      next = 0.72;
      label = '🌙 Loş Galeri Gece Işığı (%72)';
    } else {
      next = 1.00;
      label = '☀️ Tam Dijital Monitör Parlaklığı (%100)';
    }

    updateSettings(_settings.copyWith(
      matteDimmingFactor: next,
      enableAmbientDimming: next < 0.98,
    ));
    _showTransientStatus(label);
  }

  @override
  void dispose() {
    _cycleTimer?.cancel();
    _cycleTimer = null;
    super.dispose();
  }
}
