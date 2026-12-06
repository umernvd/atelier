import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/router/router.dart';
import 'core/theme/theme.dart';
import 'core/utils/app_logger.dart';

void main() {
  // Last-resort guard against unhandled async errors (e.g. a token refresh
  // that fails with `AuthRetryableFetchException` on a connection reset).
  // Without it, such errors become unhandled zone exceptions.
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      try {
        await Supabase.initialize(
          url: const String.fromEnvironment(
            'SUPABASE_URL',
            defaultValue: 'https://ahptchwxnybwveiibkaz.supabase.co',
          ),
          anonKey: const String.fromEnvironment(
            'SUPABASE_ANON_KEY',
            defaultValue:
                'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFocHRjaHd4bnlid3ZlaWlia2F6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzU4MTA0OTAsImV4cCI6MjA5MTM4NjQ5MH0.htnVDdf6sMVQQ1R-BrNwDGFIOsfz5Ws_NG7rFnwu9YM',
          ),
        );

        // Token refreshes that fail on a dropped network are pushed onto this
        // stream as errors (`AuthRetryableFetchException`, `SocketException`).
        // Without an `onError` handler they surface as uncaught async
        // exceptions. Never rethrow: a failed refresh is not a sign-out.
        Supabase.instance.client.auth.onAuthStateChange.listen(
          (data) {
            AppLogger.info('auth', 'event ${data.event.name}');
          },
          onError: (Object error, StackTrace stack) {
            AppLogger.error(
              'auth',
              'auth stream error (network); session kept',
              error,
              stack,
            );
          },
        );
      } catch (e, stack) {
        // A failed session restore (cold start while offline, stale token)
        // must never crash app startup. The persisted session is left
        // untouched: the next successful request refreshes it.
        AppLogger.error('supabase', 'initialize failed; continuing', e, stack);
      }

      runApp(ProviderScope(child: const AtelierApp()));
    },
    (error, stack) {
      AppLogger.error('zone', 'uncaught async error', error, stack);
    },
  );
}

class AtelierApp extends StatelessWidget {
  const AtelierApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MaterialApp.router(
          title: 'Atelier',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          routerConfig: appRouter,
        );
      },
    );
  }
}
