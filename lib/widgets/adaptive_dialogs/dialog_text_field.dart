import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

class DialogTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String? hintText;
  final String? labelText;
  final String? initialText;
  final String? counterText;
  final String? prefixText;
  final String? suffixText;
  final Widget? suffix;
  final String? errorText;
  final bool readOnly;
  final TextStyle? textStyle;
  final bool obscureText;
  final bool isDestructive = false;
  final int? minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final int? maxLength;
  final bool autocorrect = true;
  final TextCapitalization textCapitalization;
  final SpellCheckConfiguration? spellCheckConfiguration;
  final void Function(String)? onSubmitted;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;

  const DialogTextField({
    super.key,
    this.hintText,
    this.labelText,
    this.initialText,
    this.prefixText,
    this.suffixText,
    this.suffix,
    this.minLines,
    this.maxLines,
    this.keyboardType,
    this.maxLength,
    this.controller,
    this.counterText,
    this.errorText,
    this.obscureText = false,
    this.readOnly = false,
    this.textCapitalization = TextCapitalization.none,
    this.spellCheckConfiguration = const SpellCheckConfiguration.disabled(),
    this.textStyle,
    this.textInputAction,
    this.onSubmitted,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final prefixText = this.prefixText;
    final suffixText = this.suffixText;
    final suffix = this.suffix;
    final errorText = this.errorText;
    final theme = Theme.of(context);
    switch (theme.platform) {
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return TextField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscureText,
          readOnly: readOnly,
          style: textStyle,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          autocorrect: autocorrect,
          textCapitalization: textCapitalization,
          spellCheckConfiguration: spellCheckConfiguration,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            errorText: errorText,
            hintText: hintText,
            labelText: labelText,
            prefixText: prefixText,
            suffixText: suffixText,
            counterText: counterText,
            suffixIcon: suffix,
          ),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoTextField(
              controller: controller,
              focusNode: focusNode,
              obscureText: obscureText,
              readOnly: readOnly,
              style: textStyle,
              minLines: minLines,
              maxLines: maxLines,
              maxLength: maxLength,
              keyboardType: keyboardType,
              autocorrect: autocorrect,
              prefix: prefixText != null ? Text(prefixText) : null,
              suffix: suffix ?? (suffixText != null ? Text(suffixText) : null),
              placeholder: labelText ?? hintText,
              textInputAction: textInputAction,
              onSubmitted: onSubmitted,
            ),
            if (errorText != null)
              Text(
                errorText,
                style: TextStyle(fontSize: 11, color: theme.colorScheme.error),
                textAlign: TextAlign.left,
              ),
          ],
        );
    }
  }
}
