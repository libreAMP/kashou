import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'app_icon.dart';

final searchAsked = ValueNotifier(0);

double get searchFieldHeight => isDesktop ? 34 : 44;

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
        style: TextStyle(
            fontSize: glassTitleSize,
            letterSpacing: 0,
            color: scheme.onSurface),
        placeholderStyle: TextStyle(
          fontSize: glassTitleSize,
          letterSpacing: 0,
          color: scheme.onSurface.withValues(alpha: 0.45),
        ),
        itemColor: scheme.onSurface,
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
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF242426)
                  : const Color(0x1F767680),
              borderRadius: BorderRadius.circular(searchFieldHeight / 2),
            ),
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

class QueryField extends StatelessWidget {
  const QueryField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    void changed(String v) => onChanged(v.trim());
    if (usesLiquidGlass(context)) {
      return AppSearchField(
          autofocus: autofocus, placeholder: hint, onChanged: changed);
    }
    return SearchBar(
      autoFocus: autofocus,
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(
          Theme.of(context).colorScheme.surfaceContainerHighest),
      leading: const Padding(
        padding: EdgeInsets.only(left: 8),
        child: AppIcon(Icons.search_rounded),
      ),
      hintText: hint,
      onChanged: changed,
    );
  }
}
