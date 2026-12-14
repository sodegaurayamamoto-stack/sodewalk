import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/vegetable.dart';

/// 引き継ぎコード発行の結果。
/// status: success / invalid / revoked / locked / busy / error / network
class TransferIssueResult {
  final String status;
  final String code;
  const TransferIssueResult(this.status, {this.code = ''});
  bool get isSuccess => status == 'success' && code.isNotEmpty;
}

/// 引き継ぎコード受取の結果。
/// status: success / invalid / used / locked / busy / error / network
class TransferRedeemResult {
  final String status;
  final int points;
  final String payload;
  const TransferRedeemResult(
    this.status, {
    this.points = 0,
    this.payload = '',
  });
  bool get isSuccess => status == 'success';
}

class GoogleSheetsService {
  static const String _scriptUrl =
      'https://script.google.com/macros/s/AKfycbyrGbHHe6_bpEstTqpatzaD-0aAdLVqgecESBTFWopkVkrRJoNEpgDj8AOXwgDPpPOn/exec';

  static String lastDebugInfo = '';

  /// 直前の注文が「無効にされた端末」として断られたかどうか。
  static bool lastOrderRevoked = false;

  Future<List<Vegetable>> fetchVegetables() async {
    try {
      final uri = Uri.parse(_scriptUrl).replace(queryParameters: {
        'action': 'getVegetables',
      });

      final response = await http.get(uri);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final items = (data['items'] as List<dynamic>? ?? [])
            .map((item) => Vegetable.fromJson(item as Map<String, dynamic>))
            .toList();
        return items;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<bool> submitOrder({
    required String name,
    required String address,
    required String phone,
    required String itemName,
    required int itemPoints,
    String pickupLocation = '',
    String residence = '',
    int pointBalance = 0,
    String deviceId = '',
  }) async {
    lastOrderRevoked = false;
    try {
      // GASはPOSTに対して302リダイレクトを返す仕様のため、
      // クエリパラメータ付きのGETリクエストで送信する
      final uri = Uri.parse(_scriptUrl).replace(queryParameters: {
        'name': name,
        'address': address,
        'phone': phone,
        'itemName': itemName,
        'itemPoints': itemPoints.toString(),
        'pickupLocation': pickupLocation,
        'residence': residence,
        'pointBalance': pointBalance.toString(),
        'deviceId': deviceId,
      });

      final response = await http.get(uri);

      GoogleSheetsService.lastDebugInfo =
          'statusCode: ${response.statusCode}\nbody: ${response.body}';

      if (response.statusCode == 200) {
        if (response.body.contains('revoked')) {
          lastOrderRevoked = true;
          return false;
        }
        return response.body.contains('success');
      }
      return false;
    } catch (e) {
      GoogleSheetsService.lastDebugInfo = 'エラー: $e';
      return false;
    }
  }

  /// レシピ一覧のJSON文字列を取得する。失敗したらnull。
  Future<String?> fetchRecipesJson() async {
    try {
      final uri = Uri.parse(_scriptUrl).replace(queryParameters: {
        'action': 'getRecipes',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return utf8.decode(response.bodyBytes);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // --- データ引き継ぎ（8桁コード） ---

  /// GASへJSONをPOSTする。302が返ったら、移動先を自分で取りに行く。
  /// 通信できなければnullを返す。
  Future<Map<String, dynamic>?> _postJson(Map<String, dynamic> body) async {
    try {
      var response = await http
          .post(
            Uri.parse(_scriptUrl),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 30));

      final code = response.statusCode;
      if (code == 301 || code == 302 || code == 303 || code == 307 || code == 308) {
        final location = response.headers['location'];
        if (location == null || location.isEmpty) return null;
        response = await http
            .get(Uri.parse(location))
            .timeout(const Duration(seconds: 30));
      }

      if (response.statusCode != 200) return null;
      final decoded = json.decode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (e) {
      return null;
    }
  }

  /// 引き継ぎコードを発行する（データをGASに預ける）。
  Future<TransferIssueResult> issueTransfer({
    required String deviceId,
    required int points,
    required String payload,
  }) async {
    final res = await _postJson({
      'action': 'issueTransfer',
      'deviceId': deviceId,
      'points': points,
      'payload': payload,
    });
    if (res == null) return const TransferIssueResult('network');
    final status = (res['result'] as String?) ?? 'error';
    if (status == 'success') {
      return TransferIssueResult(
        status,
        code: (res['code'] ?? '').toString(),
      );
    }
    return TransferIssueResult(status);
  }

  /// 8桁コードでデータを受け取る。
  Future<TransferRedeemResult> redeemTransfer({
    required String code,
    required String deviceId,
  }) async {
    final res = await _postJson({
      'action': 'redeemTransfer',
      'deviceId': deviceId,
      'code': code,
    });
    if (res == null) return const TransferRedeemResult('network');
    final status = (res['result'] as String?) ?? 'error';
    if (status == 'success') {
      final rawPoints = res['points'];
      final points = rawPoints is num ? rawPoints.toInt() : 0;
      return TransferRedeemResult(
        status,
        points: points,
        payload: (res['payload'] ?? '').toString(),
      );
    }
    return TransferRedeemResult(status);
  }
}
