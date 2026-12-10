import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/auth/presentation/auth_scaffold.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class MemberPinScreen extends ConsumerStatefulWidget {
  const MemberPinScreen({required this.memberId, super.key});

  final String memberId;

  static const pinKey = Key('member-pin');
  static const submitKey = Key('member-pin-submit');

  @override
  ConsumerState<MemberPinScreen> createState() => _MemberPinScreenState();
}

class _MemberPinScreenState extends ConsumerState<MemberPinScreen> {
  final _pin = TextEditingController();
  var _loading = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .signIn(widget.memberId, pin: _pin.text.trim());
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final mock = ref.watch(appConfigProvider).useMockData;
    final hint = MockAccess.pinFor(widget.memberId);
    final member = ref.watch(directoryProvider).where(
          (item) => item.id == widget.memberId,
        );
    final name = member.isEmpty ? widget.memberId : member.first.name;
    return AuthScaffold(
      title: name,
      subtitle: strings.pinHelp,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mock && hint.isNotEmpty)
            Text(strings.demoPin(hint),
                style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          AppTextField(
            key: MemberPinScreen.pinKey,
            controller: _pin,
            label: strings.memberPin,
            keyboardType: TextInputType.number,
            obscureText: true,
          ),
          AuthErrorText(_error),
          const SizedBox(height: 16),
          PrimaryButton(
            key: MemberPinScreen.submitKey,
            label: strings.continueLabel,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
