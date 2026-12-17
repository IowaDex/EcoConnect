import 'package:flutter/material.dart';

/// Responsive, presentational shell for EcoConnect browser-based portals.
///
/// The caller provides navigation and handles selection. This widget makes no
/// routing or authorization decisions.
class WebPortalShell extends StatelessWidget {
  const WebPortalShell({
    required this.title,
    required this.child,
    required this.navigationItems,
    required this.selectedNavigationItem,
    required this.onNavigationSelected,
    this.description,
    this.brandName = 'EcoConnect',
    this.brandCaption = 'Community services',
    this.userName,
    this.userRoleLabel,
    this.headerTrailing,
    super.key,
  });

  final String title;
  final String? description;
  final String brandName;
  final String brandCaption;
  final List<WebPortalNavItem> navigationItems;
  final String? selectedNavigationItem;
  final ValueChanged<String> onNavigationSelected;
  final String? userName;
  final String? userRoleLabel;
  final Widget? headerTrailing;
  final Widget child;

  static const _breakpoint = 820.0;
  static const _green = Color(0xFF287A45);
  static const _ink = Color(0xFF20352A);
  static const _canvas = Color(0xFFF5F7F4);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < _breakpoint;
        return Scaffold(
          backgroundColor: _canvas,
          appBar: compact
              ? AppBar(
                  backgroundColor: Colors.white,
                  foregroundColor: _ink,
                  elevation: 0,
                  titleSpacing: 0,
                  title: Text(brandName),
                  actions: [
                    if (userName != null || userRoleLabel != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: const Color(0xFFE7F2E9),
                          foregroundColor: _green,
                          child: Text(_initials(userName ?? userRoleLabel!)),
                        ),
                      ),
                  ],
                )
              : null,
          drawer: compact
              ? Drawer(
                  child: SafeArea(
                    child: _navigation(
                      onSelected: (id) {
                        Navigator.of(context).pop();
                        onNavigationSelected(id);
                      },
                    ),
                  ),
                )
              : null,
          body: Row(
            children: [
              if (!compact)
                SizedBox(
                  width: 252,
                  child: Material(
                    color: Colors.white,
                    child: SafeArea(
                      right: false,
                      child: _navigation(onSelected: onNavigationSelected),
                    ),
                  ),
                ),
              Expanded(child: _pageArea(compact)),
            ],
          ),
        );
      },
    );
  }

  Widget _navigation({required ValueChanged<String> onSelected}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 16, 22),
          child: Row(
            children: [
              const Icon(Icons.eco_rounded, color: _green, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      brandName,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      brandCaption,
                      style: const TextStyle(
                        color: Color(0xFF718078),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'WORKSPACE',
            style: TextStyle(
              color: Color(0xFF87938B),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final item in navigationItems)
                ListTile(
                  onTap: () => onSelected(item.id),
                  selected: item.id == selectedNavigationItem,
                  selectedTileColor: const Color(0xFFEAF4EC),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  leading: Icon(item.icon, size: 20),
                  title: Text(item.label),
                  dense: true,
                ),
            ],
          ),
        ),
        if (userName != null || userRoleLabel != null) ...[
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xFFE7F2E9),
                  foregroundColor: _green,
                  child: Text(_initials(userName ?? userRoleLabel!)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (userName != null)
                        Text(
                          userName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      if (userRoleLabel != null)
                        Text(
                          userRoleLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF718078),
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _pageArea(bool compact) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 600;
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 6),
              Text(
                description!,
                style: const TextStyle(
                  color: Color(0xFF718078),
                  fontSize: 14,
                ),
              ),
            ],
          ],
        );

        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 20 : 36,
            vertical: compact ? 24 : 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (headerTrailing == null)
                heading
              else if (narrow)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 16),
                    headerTrailing!,
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 20),
                    headerTrailing!,
                  ],
                ),
              const SizedBox(height: 24),
              Expanded(child: child),
            ],
          ),
        );
      },
    );
  }

  static String _initials(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();
}

/// Caller-defined navigation entry for [WebPortalShell].
class WebPortalNavItem {
  const WebPortalNavItem({
    required this.id,
    required this.label,
    required this.icon,
  });

  /// Stable ID passed to [WebPortalShell.onNavigationSelected].
  final String id;
  final String label;
  final IconData icon;
}
