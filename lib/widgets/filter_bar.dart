import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    required this.count,
    required this.selected,
    required this.onSelected,
  });

  final int count;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final filters = ['All Titles', 'Owned', 'Want-to-Watch'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((label) {
          final isSelected = selected == label;
          final labelText = label == 'All Titles' ? '$label  $count' : label;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(labelText),
              selected: isSelected,
              onSelected: (_) => onSelected(label),
              showCheckmark: false,
              backgroundColor: AppColors.surface,
              selectedColor: AppColors.accent,
              side: BorderSide(
                color: isSelected
                    ? AppColors.accent
                    : Colors.white.withValues(alpha: 0.08),
              ),
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
          );
        }).toList(),
      ),
    );
  }
}
