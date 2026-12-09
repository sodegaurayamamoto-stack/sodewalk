import 'package:flutter/material.dart';
import '../models/recipe.dart';

/// レシピの詳細（材料・手順）を表示する画面。
class RecipeDetailPage extends StatelessWidget {
  final Recipe recipe;
  const RecipeDetailPage({super.key, required this.recipe});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back, color: Colors.blueGrey, size: 28),
                label: const Text('戻る', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe.title,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, height: 1.3),
                    ),
                    const SizedBox(height: 12),
                    Text(recipe.description, style: TextStyle(fontSize: 16, color: Colors.grey.shade700, height: 1.5)),
                    const SizedBox(height: 24),
                    Text('材料（${recipe.servings}人分）', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ...recipe.ingredients.map(_buildIngredientRow),
                    const SizedBox(height: 32),
                    const Text('作り方', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ...recipe.steps.asMap().entries.map((entry) => _buildStepCard(entry.key + 1, entry.value)),
                    if (recipe.notes != null) ...[
                      const SizedBox(height: 24),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.lightbulb_outline, color: Colors.orange),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(recipe.notes!, style: const TextStyle(fontSize: 14, height: 1.5)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 「大根 1本」のような1行を、名前（左）と分量（右）に分けて表示する。
  /// 最後のスペースより前を名前、後ろを分量とみなす。
  Widget _buildIngredientRow(String line) {
    final text = line.replaceAll('　', ' ').trim();
    final index = text.lastIndexOf(' ');
    final name = index > 0 ? text.substring(0, index) : text;
    final amount = index > 0 ? text.substring(index + 1) : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(name, style: const TextStyle(fontSize: 16, height: 1.4)),
          ),
          if (amount.isNotEmpty) ...[
            const SizedBox(width: 12),
            Text(amount, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, height: 1.4)),
          ],
        ],
      ),
    );
  }

  Widget _buildStepCard(int stepNumber, RecipeStep step) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(color: Colors.orange, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text('$stepNumber', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.text, style: const TextStyle(fontSize: 16, height: 1.6)),
                if (step.timerSeconds != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.timer_outlined, size: 16, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text('約${(step.timerSeconds! / 60).round()}分', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
