import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_settings.dart';

const String softIgnoreEventType = 'net.f0rest.msc4584.soft_ignore_config';

const String _softIgnoreStateIgnore = 'ignore';

const String _softIgnoreStateAllow = 'allow';

extension SoftIgnoreExtension on Client {
  Map<String, Object?> get _softIgnoreConfig =>
      accountData[softIgnoreEventType]?.content ?? const {};

  bool get softIgnoreEnabled =>
      _softIgnoreConfig.tryGet<bool>('enabled') ?? true;

  List<String> get softIgnoredUsers => _softIgnoredEntities('users');

  List<String> get softIgnoredRooms => _softIgnoredEntities('rooms');

  List<String> get softIgnoredServers => _softIgnoredEntities('servers');

  /// Resolves whether [userId] is soft-ignored per MSC4584: an explicit
  /// "allow" overrides a server-level ignore, while "ignore"/"deny" always
  /// win.
  bool isSoftIgnoredUser(String userId) {
    if (!softIgnoreEnabled) return false;
    final users =
        _softIgnoreConfig.tryGetMap<String, String>('users') ?? const {};
    final state = users[userId];
    if (state == _softIgnoreStateIgnore || state == 'deny') return true;
    if (state == _softIgnoreStateAllow) return false;
    final domain = userId.domain;
    if (domain == null) return false;
    final servers =
        _softIgnoreConfig.tryGetMap<String, String>('servers') ?? const {};
    return servers[domain] == _softIgnoreStateIgnore;
  }

  bool isSoftIgnoredRoom(String roomId) {
    if (!softIgnoreEnabled) return false;
    final rooms =
        _softIgnoreConfig.tryGetMap<String, String>('rooms') ?? const {};
    final state = rooms[roomId];
    return state == _softIgnoreStateIgnore || state == 'deny';
  }

  /// Soft ignore as applied by the UI, i.e. only when the local feature
  /// toggle is enabled as well.
  bool shouldHideSoftIgnoredUser(String userId) =>
      AppSettings.useSoftIgnores.value && isSoftIgnoredUser(userId);

  bool shouldHideSoftIgnoredRoom(String roomId) =>
      AppSettings.useSoftIgnores.value && isSoftIgnoredRoom(roomId);

  Future<void> setSoftIgnoreEnabled(bool enabled) =>
      _updateSoftIgnoreConfig({'enabled': enabled});

  Future<void> addSoftIgnoreUser(String userId) =>
      _setSoftIgnoreEntity('users', userId, _softIgnoreStateIgnore);

  Future<void> removeSoftIgnoreUser(String userId) =>
      _removeSoftIgnoreEntity('users', userId);

  Future<void> addSoftIgnoreRoom(String roomId) =>
      _setSoftIgnoreEntity('rooms', roomId, _softIgnoreStateIgnore);

  Future<void> removeSoftIgnoreRoom(String roomId) =>
      _removeSoftIgnoreEntity('rooms', roomId);

  // servers may only map to "ignore" per MSC4584, so there is no way to set
  // them to "allow"; removing the entry un-ignores them.
  Future<void> addSoftIgnoreServer(String server) =>
      _setSoftIgnoreEntity('servers', server, _softIgnoreStateIgnore);

  Future<void> removeSoftIgnoreServer(String server) =>
      _removeSoftIgnoreEntity('servers', server);

  List<String> _softIgnoredEntities(String key) {
    final entities = _softIgnoreConfig.tryGetMap<String, String>(key);
    if (entities == null) return const [];
    return entities.entries
        .where((entry) => entry.value == _softIgnoreStateIgnore)
        .map((entry) => entry.key)
        .toList();
  }

  Future<void> _updateSoftIgnoreConfig(Map<String, Object?> updates) async {
    final content = {..._softIgnoreConfig, ...updates};
    await setAccountData(userID!, softIgnoreEventType, content);
  }

  Future<void> _setSoftIgnoreEntity(
    String key,
    String entity,
    String state,
  ) async {
    final entities = _softIgnoreConfig.tryGetMap<String, String>(key) ?? {};
    entities[entity] = state;
    await _updateSoftIgnoreConfig({key: entities});
  }

  /// Removes the entity key from the config instead of setting it to "allow".
  Future<void> _removeSoftIgnoreEntity(String key, String entity) async {
    final entities = _softIgnoreConfig.tryGetMap<String, String>(key);
    if (entities == null || !entities.containsKey(entity)) return;
    entities.remove(entity);
    await _updateSoftIgnoreConfig({key: entities});
  }
}
