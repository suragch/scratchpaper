import '../services/storage_service.dart';
import '../services/wakelock_service.dart';
import '../state/game_controller.dart';

/// Lightweight dependency container initialized once at startup.
class ServiceLocator {
  ServiceLocator._({
    required this.storage,
    required this.wakelock,
    required this.gameController,
  });

  final StorageService storage;
  final WakelockService wakelock;
  final GameController gameController;

  static Future<ServiceLocator> initialize() async {
    final storage = await SqliteStorageService.create();
    final wakelock = WakelockPlusService();
    final gameController = GameController(
      storage: storage,
      wakelock: wakelock,
    );
    await gameController.initialize();
    return ServiceLocator._(
      storage: storage,
      wakelock: wakelock,
      gameController: gameController,
    );
  }
}
