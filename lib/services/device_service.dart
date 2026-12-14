import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

/// 次回から自動入力するために、端末に保存しておく注文者情報。
class SavedOrderInfo {
  final String name;
  final String address;
  final String phone;
  final bool receiveAtHome;
  final bool isOutOfCity;
  final String pickupLocation;

  const SavedOrderInfo({
    required this.name,
    required this.address,
    required this.phone,
    required this.receiveAtHome,
    required this.isOutOfCity,
    required this.pickupLocation,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'address': address,
        'phone': phone,
        'receiveAtHome': receiveAtHome,
        'isOutOfCity': isOutOfCity,
        'pickupLocation': pickupLocation,
      };

  factory SavedOrderInfo.fromJson(Map<String, dynamic> json) {
    return SavedOrderInfo(
      name: (json['name'] as String?) ?? '',
      address: (json['address'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      receiveAtHome: (json['receiveAtHome'] as bool?) ?? true,
      isOutOfCity: (json['isOutOfCity'] as bool?) ?? false,
      pickupLocation: (json['pickupLocation'] as String?) ?? '',
    );
  }
}

/// 端末ID（注文や引き継ぎの本人確認用）と、保存した注文者情報を扱う。
class DeviceService {
  static const String _deviceIdKey = 'device_id_v1';
  static const String _savedOrderKey = 'saved_order_info_v1';

  /// 端末IDを返す。なければ新しく作って保存する（32文字の英数字）。
  Future<String> getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.length >= 8) {
      return existing;
    }
    return regenerateDeviceId();
  }

  /// 端末IDを新しく作り直す（引き継ぎで古い端末になったときに使う）。
  Future<String> regenerateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    final id = buffer.toString();
    await prefs.setString(_deviceIdKey, id);
    return id;
  }

  /// 保存した注文者情報を返す。なければnull。
  Future<SavedOrderInfo?> loadSavedOrderInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_savedOrderKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = json.decode(raw);
      if (decoded is Map<String, dynamic>) {
        return SavedOrderInfo.fromJson(decoded);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveOrderInfo(SavedOrderInfo info) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_savedOrderKey, json.encode(info.toJson()));
  }

  Future<void> clearSavedOrderInfo() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_savedOrderKey);
  }
}
