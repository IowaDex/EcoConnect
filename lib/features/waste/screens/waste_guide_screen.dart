import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/waste_category.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/eco_card.dart';
import '../../../core/widgets/section_header.dart';

/// What the barangay collects and what it turns away, per waste category.
///
/// Opened from the waste upload form, the pickup request form and the resident
/// dashboard, so a resident can check before they submit instead of learning
/// from a rejection.
class WasteGuideScreen extends StatelessWidget {
  const WasteGuideScreen({super.key, this.initialCategory});

  /// The category the resident was looking at when they opened the guide. Its
  /// card is outlined so the answer is where their eye already is.
  final WasteCategory? initialCategory;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: 'Waste guide',
              subtitle: 'What the barangay collects and what it does not.',
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/user'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
                children: [
                  const _IntroCard(),
                  const SizedBox(height: 14),
                  for (final category in WasteCategory.values) ...[
                    _CategoryGuideCard(
                      category: category,
                      highlighted: category == initialCategory,
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'When in doubt, ask barangay staff or visit the Barangay '
                    'Hall. Waste that is not on the allowed list may be '
                    'rejected during validation.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.5,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard();

  @override
  Widget build(BuildContext context) {
    return EcoCard(
      color: AppColors.mintSoft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.recycling_rounded,
            size: 22,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Segregate before pickup. Pick the right category when you '
              'upload waste or request a collection, and check the list below '
              'first so your submission is not rejected.',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.forest.withValues(alpha: 0.9),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryGuideCard extends StatelessWidget {
  const _CategoryGuideCard({required this.category, required this.highlighted});

  final WasteCategory category;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return EcoCard(
      borderColor: highlighted ? category.color.withValues(alpha: 0.55) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(category.icon, size: 18, color: category.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.label,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.hint,
                      style: const TextStyle(
                        fontSize: 10,
                        height: 1.4,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ListBlock(
            title: 'ALLOWED',
            color: AppColors.primary,
            icon: Icons.check_circle_rounded,
            items: category.allowed,
          ),
          const SizedBox(height: 10),
          _ListBlock(
            title: 'NOT ALLOWED',
            color: AppColors.error,
            icon: Icons.cancel_rounded,
            items: category.notAllowed,
          ),
        ],
      ),
    );
  }
}

class _ListBlock extends StatelessWidget {
  const _ListBlock({
    required this.title,
    required this.color,
    required this.icon,
    required this.items,
  });

  final String title;
  final Color color;
  final IconData icon;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            color: color,
          ),
        ),
        const SizedBox(height: 6),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 13, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
