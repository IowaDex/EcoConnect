import 'package:flutter/foundation.dart';

enum AppPlatform { mobile, web, unsupported }

class PlatformRolePolicy {
  const PlatformRolePolicy._();

  static AppPlatform get currentPlatform {
    if (kIsWeb) return AppPlatform.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => AppPlatform.mobile,
      _ => AppPlatform.unsupported,
    };
  }

  static const supportedPlatforms = {AppPlatform.mobile, AppPlatform.web};

  static bool allows(AppPlatform platform) =>
      supportedPlatforms.contains(platform);

  static const supportedPlatformLabel = 'the mobile app or web app';
}
