import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'device_service.dart';
import 'storage_service.dart';

/// アプリ内データ（ポイント・ガウラ図鑑・ガウラコイン・保存した入力内容）を
/// 8桁の引き継ぎコードで別端末へ移すためのバックアップ・復元処理。
///
/// 歩数の履歴は、ヘルスコネクトから読み取ったデータに由来するため、
/// サーバーへ送らないよう、引き継ぎデータには含めない。
class BackupService {
  final StorageService _storage = StorageService();
  final DeviceService _device = DeviceService();

  // storage_service.dart と同じキー名
  static const String _gauraKey = 'collected_gaura';
  static const String _gauraCoinKey = 'gaura_coins';

  /// 現在のデータを1つのJSON文字列にエンコードする（歩数の履歴は含めない）。
  Future<String> exportData() async {
    final prefs = await SharedPreferences.getInstance();
    final points = await _storage.getPoints();
    final saved = await _device.loadSavedOrderInfo();

    final payload = <String, dynamic>{
      'version': 4,
      'points': points,
      'gaura': prefs.getStringList(_gauraKey) ?? <String>[],
      'gauraCoins': prefs.getInt(_gauraCoinKey) ?? 0,
      'savedOrder': saved?.toJson(),
    };

    return json.encode(payload);
  }

  /// 受け取ったデータをデコードし、ポイントなどを上書き保存する。
  /// ガウラ図鑑は、この端末にある分と足し合わせる（減らさない）。
  /// ガウラコインは、多いほうを採用する。
  /// 保存した入力内容は、データに含まれていれば上書きする。
  /// 古い形式のデータに歩数の履歴が含まれていた場合は、それも取り込む。
  /// 成功した場合はtrue、フォーマットが不正な場合はfalseを返す。
  Future<bool> importData(String rawData) async {
    try {
      final decoded = json.decode(rawData) as Map<String, dynamic>;
      final points = decoded['points'] as int;

      await _storage.setPoints(points);

      final prefs = await SharedPreferences.getInstance();

      // --- 歩数の履歴（古い形式のデータにだけ入っている） ---
      final monthlySteps = decoded['monthlySteps'];
      if (monthlySteps is Map<String, dynamic>) {
        for (final entry in monthlySteps.entries) {
          final value = entry.value;
          if (value is String) {
            await prefs.setString(entry.key, value);
          }
        }
      }

      // --- ガウラ図鑑 ---
      final gauraRaw = decoded['gaura'];
      if (gauraRaw is List) {
        final merged = <String>{
          ...(prefs.getStringList(_gauraKey) ?? <String>[]),
          ...gauraRaw.map((e) => e.toString()),
        };
        await prefs.setStringList(_gauraKey, merged.toList());
      }

      // --- ガウラコイン ---
      final coinRaw = decoded['gauraCoins'];
      if (coinRaw is int) {
        final current = prefs.getInt(_gauraCoinKey) ?? 0;
        final best = coinRaw > current ? coinRaw : current;
        await prefs.setInt(_gauraCoinKey, best.clamp(0, 999));
      }

      // --- 保存した入力内容（次回から自動入力） ---
      final savedRaw = decoded['savedOrder'];
      if (savedRaw is Map<String, dynamic>) {
        await _device.saveOrderInfo(SavedOrderInfo.fromJson(savedRaw));
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  /// この端末のアプリ内データをすべて消す（引き継ぎコード発行後に使う）。
  /// 利用規約に同意済みかどうかだけは残す。
  Future<void> clearAllLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    final termsAgreed = prefs.getBool('terms_agreed') ?? false;
    await prefs.clear();
    if (termsAgreed) {
      await prefs.setBool('terms_agreed', true);
    }
  }
}
