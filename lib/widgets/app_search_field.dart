import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'glass_surface.dart';

double get searchFieldHeight => isDesktop ? 34 : 40;

class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    this.controller,
    this.focusNode,
    required this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.showsCancelButton = false,
    this.onCancel,
    this.autofocus = false,
    this.enabled = true,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool showsCancelButton;
  final VoidCallback? onCancel;
  final bool autofocus;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final field = SizedBox(
      height: searchFieldHeight,
      child: CupertinoSearchTextField(
        controller: controller,
        focusNode: focusNode,
        placeholder: placeholder,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        autofocus: autofocus,
        enabled: enabled,
        borderRadius: BorderRadius.circular(searchFieldHeight / 2),
        backgroundColor: Colors.transparent,
        style: TextStyle(fontSize: glassTitleSize, color: scheme.onSurface),
        placeholderStyle: TextStyle(
          fontSize: glassTitleSize,
          color: scheme.onSurface.withValues(alpha: 0.45),
        ),
        itemColor: scheme.onSurface.withValues(alpha: 0.45),
        itemSize: isDesktop ? 16 : 19,
        prefixInsets: const EdgeInsetsDirectional.fromSTEB(14, 0, 4, 1),
        suffixInsets: const EdgeInsetsDirectional.fromSTEB(0, 0, 14, 1),
        padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 12, 6),
      ),
    );
    // same tree either way or focus drops the keyboard
    return Row(
      children: [
        Expanded(
          child: GlassSurface(
            borderRadius: BorderRadius.circular(searchFieldHeight / 2),
            child: field,
          ),
        ),
        if (showsCancelButton)
          CupertinoButton(
            padding: const EdgeInsets.only(left: 8),
            minimumSize: Size.zero,
            onPressed: onCancel,
            child: Text(
              'Cancel',
              style: TextStyle(fontSize: glassTitleSize, color: scheme.primary),
            ),
          ),
      ],
    );
  }
}
