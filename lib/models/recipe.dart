/// 手順1つ分。timerSecondsがあるときは、タイマーの目安時間を表示する。
class RecipeStep {
  final String text;
  final int? timerSeconds;

  RecipeStep({required this.text, this.timerSeconds});

  factory RecipeStep.fromJson(Map<String, dynamic> json) {
    final timer = json['timer_seconds'];
    return RecipeStep(
      text: (json['text'] ?? '').toString(),
      timerSeconds: timer is num ? timer.toInt() : null,
    );
  }
}

class Recipe {
  final String id;
  final String title;
  final String description;
  final int servings;
  final String? notes;
  final List<String> ingredients;
  final List<RecipeStep> steps;

  Recipe({
    required this.id,
    required this.title,
    required this.description,
    required this.servings,
    this.notes,
    required this.ingredients,
    required this.steps,
  });

  factory Recipe.fromJson(Map<String, dynamic> json) {
    final rawNotes = (json['notes'] ?? '').toString().trim();
    final rawServings = json['servings'];
    return Recipe(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      servings: rawServings is num ? rawServings.toInt() : 4,
      notes: rawNotes.isEmpty ? null : rawNotes,
      ingredients: (json['ingredients'] as List<dynamic>? ?? [])
          .whereType<String>()
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      steps: (json['steps'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(RecipeStep.fromJson)
          .where((s) => s.text.trim().isNotEmpty)
          .toList(),
    );
  }
}

class VegetableRecipeGroup {
  final String id;
  final String name;
  final List<Recipe> recipes;

  VegetableRecipeGroup({
    required this.id,
    required this.name,
    required this.recipes,
  });

  factory VegetableRecipeGroup.fromJson(Map<String, dynamic> json) {
    return VegetableRecipeGroup(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      recipes: (json['recipes'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Recipe.fromJson)
          .toList(),
    );
  }
}
