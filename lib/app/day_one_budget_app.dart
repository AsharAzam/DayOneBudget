import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/app_router.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/app/theme/app_theme.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/presentation/theme_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class DayOneBudgetApp extends ConsumerWidget {
  const DayOneBudgetApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final language = ref.watch(languageControllerProvider).appLanguage;
    final themeMode =
        ref.watch(themeModeControllerProvider).asData?.value ?? ThemeMode.light;
    final notice = ref.watch(startupNoticeProvider);
    return MaterialApp.router(
      title: 'Day One Budget',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(language),
      darkTheme: AppTheme.dark(language),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        if (notice == null || notice.isEmpty) {
          return Scaffold(body: child);
        }
        return Scaffold(
          body: Column(
            children: [
              Material(
                color: AppColors.emeraldTint,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(notice, key: const Key('startup-notice')),
                    ),
                  ),
                ),
              ),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          ),
        );
      },
      locale: language == AppLanguage.urdu
          ? const Locale('ur')
          : const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('ur')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
