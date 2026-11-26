import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

class AcademicNavigation extends StatelessWidget {
  const AcademicNavigation({
    super.key,
    required this.selectedIndex,
    required this.coursesLabel,
    this.onSelected,
  });

  final int selectedIndex;
  final String coursesLabel;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.outline, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: [
            _destination(0, Icons.home_outlined, 'Inicio'),
            _destination(1, Icons.menu_book_outlined, coursesLabel),
            _destination(2, Icons.person_outline_rounded, 'Perfil'),
          ],
        ),
      ),
    ),
  );

  Widget _destination(int index, IconData icon, String label) {
    final selected = selectedIndex == index;
    final color = selected ? AppColors.primary : AppColors.muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: InkWell(
          onTap: onSelected == null ? null : () => onSelected!(index),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AcademicCard extends StatelessWidget {
  const AcademicCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.status,
    this.onTap,
    this.trailingChevron = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? status;
  final VoidCallback? onTap;
  final bool trailingChevron;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(color: AppColors.outline.withValues(alpha: 0.75)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.glass,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (status != null) ...[
                    Text(
                      status!,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null || trailingChevron) ...[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ],
        ),
      ),
    ),
  );
}

class AcademicMetrics extends StatelessWidget {
  const AcademicMetrics({super.key, required this.values});

  final List<(String, String)> values;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (value, label) in values)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                Text(
                  value,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
