import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class LoginField extends StatelessWidget {
  const LoginField(
    this.controller,
    this.label, {
    super.key,
    this.hint,
    this.type,
    this.secret = false,
    this.enabled = true,
    this.onChanged,
    this.onDone,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? type;
  final bool secret;
  final bool enabled;
  final VoidCallback? onChanged;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        enabled: enabled,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: type,
        onChanged: (_) => onChanged?.call(),
        onSubmitted: (_) => onDone?.call(),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          filled: true,
          border: UnderlineInputBorder(
            borderRadius:
                BorderRadius.circular(usesLiquidGlass(context) ? 14 : 20),
            borderSide: BorderSide.none,
          ),
        ),
      );
}
