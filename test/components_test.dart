import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/product_image_card.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/core/widgets/status_badges.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('primary and secondary buttons call their actions',
      (tester) async {
    var primary = 0;
    var secondary = 0;
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            PrimaryButton(label: 'Save cycle', onPressed: () => primary++),
            SecondaryButton(label: 'Defer', onPressed: () => secondary++),
            const PrimaryButton(label: 'Busy', onPressed: null, loading: true),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Save cycle'));
    await tester.tap(find.text('Defer'));
    await tester.pump();
    expect(primary, 1);
    expect(secondary, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Busy'), findsNothing);
  });

  testWidgets('text field, price, badges, and product card render',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        ListView(
          children: [
            AppTextField(controller: controller, label: 'Product name'),
            const PriceDisplay(amount: 4500),
            const PriorityBadge(kind: PriorityKind.high, label: 'High'),
            const RequestStatusBadge(
                kind: RequestStatusKind.pending, label: 'Pending'),
            const ProductImageCard(
                title: 'Full cream milk 1L',
                subtitle: 'One product',
                badge: '1'),
          ],
        ),
      ),
    );
    expect(find.text('Product name'), findsOneWidget);
    expect(find.text('Rs 4,500'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Full cream milk 1L'), findsOneWidget);
  });

  testWidgets('empty and error states expose their actions', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            SizedBox(
              height: 260,
              child: EmptyState(
                title: 'No requests yet',
                message: 'Ask the household.',
                actionLabel: 'New request',
                onAction: () {},
              ),
            ),
            SizedBox(
              height: 260,
              child: ErrorState(
                  message: 'The plan could not load.',
                  onRetry: () => retried++),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(retried, 1);
    expect(find.text('No requests yet'), findsOneWidget);
  });

  testWidgets('confirmation dialog confirms and cancels', (tester) async {
    bool? confirmed;
    String? note;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            return Column(
              children: [
                PrimaryButton(
                  label: 'Open',
                  onPressed: () async {
                    confirmed = await ConfirmationDialog.show(
                      context,
                      title: 'Approve this request?',
                      message: 'No payment is sent.',
                    );
                  },
                ),
                PrimaryButton(
                  label: 'Note',
                  onPressed: () async {
                    note = await ConfirmationDialog.showWithNote(
                      context,
                      title: 'Defer this request?',
                      message: 'It stays in the queue.',
                      noteLabel: 'Note',
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('No payment is sent.'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);

    await tester.tap(find.text('Note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Next week');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(note, 'Next week');
  });
}

Widget _app(Widget child) {
  return MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.emerald),
      scaffoldBackgroundColor: AppColors.background,
    ),
    home: Scaffold(body: child),
  );
}
