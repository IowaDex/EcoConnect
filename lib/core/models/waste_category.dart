import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Waste streams used by uploads, collection requests and designated points.
enum WasteCategory { biodegradable, recyclable, residual, special, electronic }

extension WasteCategoryX on WasteCategory {
  String get label => switch (this) {
    WasteCategory.biodegradable => 'Biodegradable',
    WasteCategory.recyclable => 'Recyclable',
    WasteCategory.residual => 'Residual',
    WasteCategory.special => 'Special waste',
    WasteCategory.electronic => 'Electronic waste',
  };

  String get shortLabel => switch (this) {
    WasteCategory.biodegradable => 'Bio',
    WasteCategory.recyclable => 'Recyclable',
    WasteCategory.residual => 'Residual',
    WasteCategory.special => 'Special',
    WasteCategory.electronic => 'E-waste',
  };

  String get hint => switch (this) {
    WasteCategory.biodegradable => 'Food scraps, leaves, garden trimmings',
    WasteCategory.recyclable => 'Plastic bottles, cans, paper, cardboard',
    WasteCategory.residual => 'Sachets, styrofoam, non-recyclable items',
    WasteCategory.special => 'Batteries, paint, chemicals, medical waste',
    WasteCategory.electronic => 'Phones, cables, appliances, circuit boards',
  };

  /// Items the barangay collects under this category. Shown in the waste
  /// guide and inline under the category picker.
  List<String> get allowed => switch (this) {
    WasteCategory.biodegradable => const [
      'Food scraps and leftovers',
      'Fruit and vegetable peels',
      'Leaves, twigs and garden trimmings',
      'Eggshells and coffee grounds',
    ],
    WasteCategory.recyclable => const [
      'Plastic bottles and clean plastic containers',
      'Aluminum and steel cans',
      'Paper, newspapers and cardboard',
      'Glass bottles and jars',
    ],
    WasteCategory.residual => const [
      'Sachets and candy wrappers',
      'Styrofoam and non-recyclable plastics',
      'Soiled tissues, napkins and diapers',
      'Broken ceramics and non-recyclable items',
    ],
    WasteCategory.special => const [
      'Batteries',
      'Paint, solvents and chemicals',
      'Medical waste such as sharps and expired medicine',
      'Fluorescent bulbs',
    ],
    WasteCategory.electronic => const [
      'Phones, chargers and cables',
      'Small appliances',
      'Circuit boards and computer parts',
      'Monitors, printers and keyboards',
    ],
  };

  /// Items the barangay turns away under this category.
  List<String> get notAllowed => switch (this) {
    WasteCategory.biodegradable => const [
      'Plastic bags and sachets',
      'Diapers and sanitary napkins',
      'Styrofoam, glass and metal',
      'Batteries, electronics and chemicals',
    ],
    WasteCategory.recyclable => const [
      'Soiled paper and greasy food containers',
      'Sachets and styrofoam',
      'Broken glass unless wrapped and labelled',
      'Hazardous and electronic waste',
    ],
    WasteCategory.residual => const [
      'Hazardous and special waste',
      'Electronic waste',
      'Medical waste',
      'Bulky items and construction debris',
    ],
    WasteCategory.special => const [
      'Mixing these items with regular waste',
      'Commercial or industrial quantities',
      'Unlabelled chemicals and open containers',
      'Electronic waste (use the e-waste category)',
    ],
    WasteCategory.electronic => const [
      'Leaking or damaged batteries',
      'Commercial or industrial quantities',
      'Mixed with regular household waste',
      'Appliances with refrigerant or gas (ask staff first)',
    ],
  };

  IconData get icon => switch (this) {
    WasteCategory.biodegradable => Icons.compost_rounded,
    WasteCategory.recyclable => Icons.recycling_rounded,
    WasteCategory.residual => Icons.delete_outline_rounded,
    WasteCategory.special => Icons.warning_amber_rounded,
    WasteCategory.electronic => Icons.devices_other_rounded,
  };

  Color get color => switch (this) {
    WasteCategory.biodegradable => const Color(0xFF6D4C41),
    WasteCategory.recyclable => AppColors.primary,
    WasteCategory.residual => AppColors.inkMuted,
    WasteCategory.special => AppColors.warning,
    WasteCategory.electronic => const Color(0xFF1565C0),
  };

  String get wireName => name;

  static WasteCategory fromName(String? name) => WasteCategory.values
      .firstWhere((c) => c.name == name, orElse: () => WasteCategory.residual);
}
