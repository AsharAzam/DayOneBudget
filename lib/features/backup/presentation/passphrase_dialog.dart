import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:material_ui/material_ui.dart';

class PassphraseDialog extends StatefulWidget {
  const PassphraseDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.passphraseLabel,
    required this.confirmPassphraseLabel,
    required this.mismatchMessage,
    required this.shortMessage,
    required this.requireMatch,
    super.key,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final String passphraseLabel;
  final String confirmPassphraseLabel;
  final String mismatchMessage;
  final String shortMessage;
  final bool requireMatch;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    required String passphraseLabel,
    required String confirmPassphraseLabel,
    required String mismatchMessage,
    required String shortMessage,
    required bool requireMatch,
  }) {
    return showDialog<String>(
      context: context,
      builder: (context) => PassphraseDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        passphraseLabel: passphraseLabel,
        confirmPassphraseLabel: confirmPassphraseLabel,
        mismatchMessage: mismatchMessage,
        shortMessage: shortMessage,
        requireMatch: requireMatch,
      ),
    );
  }

  @override
  State<PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<PassphraseDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(widget.message),
              const SizedBox(height: 16),
              AppTextField(
                controller: _first,
                label: widget.passphraseLabel,
                obscureText: true,
              ),
              if (widget.requireMatch) ...[
                const SizedBox(height: 12),
                AppTextField(
                  controller: _second,
                  label: widget.confirmPassphraseLabel,
                  obscureText: true,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              PrimaryButton(
                label: widget.confirmLabel,
                onPressed: _submit,
              ),
              const SizedBox(height: 8),
              SecondaryButton(
                label: widget.cancelLabel,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _submit() {
    final passphrase = _first.text;
    if (passphrase.length < 8) {
      setState(() => _error = widget.shortMessage);
      return;
    }
    if (widget.requireMatch && passphrase != _second.text) {
      setState(() => _error = widget.mismatchMessage);
      return;
    }
    Navigator.of(context).pop(passphrase);
  }
}
