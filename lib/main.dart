import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'services/cloud_sync_service.dart';
import 'services/revenuecat_service.dart';
import 'core/services/posthog_service.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize PostHog analytics and setup session replay before mounting widgets
  try {
    await PosthogService.instance.init();
  } catch (e) {
    debugPrint('[PostHog] initialization failed: $e');
  }

  // Initialize Supabase asynchronously to prevent blocking the UI thread
  unawaited(Future(() async {
    try {
      await CloudSyncService.initialize();
    } catch (e) {
      debugPrint('[Supabase] initialization failed: $e');
    }
  }));

  // Initialize RevenueCat asynchronously
  unawaited(Future(() async {
    try {
      await RevenueCatService.initialize();
    } catch (e) {
      debugPrint('[RevenueCat] initialize failed: $e');
    }
  }));

  runApp(
    const ProviderScope(
      child: PostHogWidget(
        child: BoutiFlowApp(),
      ),
    ),
  );
}
