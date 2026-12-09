import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/recipe.dart';
import 'google_sheets_service.dart';

/// レシピの読み込みを担当する。
/// 1. 端末に保存したレシピ（前回GASから取得したもの）
/// 2. なければ、アプリに入っているassets/recipes.json
/// を先に表示し、そのあとGASから最新を取得する。
class RecipeService {
  static const String _cacheKey = 'recipes_cache_v1';
  static const String _assetPath = 'assets/recipes.json';

  List<VegetableRecipeGroup>? _parse(String body) {
    final data = json.decode(body);
    if (data is! Map<String, dynamic>) return null;
    final list = data['vegetables'];
    if (list is! List) return null;
    return list
        .whereType<Map<String, dynamic>>()
        .map(VegetableRecipeGroup.fromJson)
        .where((g) => g.recipes.isNotEmpty)
        .toList();
  }

  /// すぐ表示できるレシピ（保存済み → アプリ内蔵の順）
  Future<List<VegetableRecipeGroup>> loadLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null) {
        final groups = _parse(cached);
        if (groups != null) return groups;
      }
    } catch (_) {}
    try {
      final asset = await rootBundle.loadString(_assetPath);
      return _parse(asset) ?? [];
    } catch (_) {
      return [];
    }
  }

  /// GASから最新を取得する。成功したら端末に保存して返す。失敗したらnull。
  Future<List<VegetableRecipeGroup>?> fetchLatest() async {
    final body = await GoogleSheetsService().fetchRecipesJson();
    if (body == null) return null;
    try {
      final groups = _parse(body);
      if (groups == null) return null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, body);
      return groups;
    } catch (_) {
      return null;
    }
  }
}
