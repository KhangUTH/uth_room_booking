import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final TextEditingController controller;
  final String? label;
  final bool enabled;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;
  late final _display = TextEditingController.fromValue(
    _masked(widget.controller.value),
  );

  TextEditingValue _masked(TextEditingValue value) =>
      value.copyWith(text: '*' * value.text.length);

  @override
  void dispose() {
    _display.dispose();
    super.dispose();
  }

  // Mobile keyboards can briefly reveal the last character even with
  // obscureText. Keep only the mask in the hidden field's editing buffer.
  TextEditingValue _edit(TextEditingValue old, TextEditingValue next) {
    if (_visible) {
      widget.controller.value = next;
      return next;
    }
    final raw = widget.controller.text;
    final before = old.text;
    final after = next.text;
    // Anchor unchanged masks to the selection so repeated '*' characters
    // do not move an insertion or deletion to the end of the password.
    final previous = old.selection;
    final current = next.selection;
    var start = 0;
    while (start < before.length &&
        start < after.length &&
        (!previous.isValid || start < previous.start) &&
        (!current.isValid || start < current.start) &&
        before[start] == after[start]) {
      start++;
    }
    var end = before.length;
    var insertedEnd = after.length;
    while (end > start &&
        insertedEnd > start &&
        (!previous.isValid || end > previous.end) &&
        (!current.isValid || insertedEnd > current.end) &&
        before[end - 1] == after[insertedEnd - 1]) {
      end--;
      insertedEnd--;
    }
    widget.controller.value = next.copyWith(
      text: raw.replaceRange(start, end, after.substring(start, insertedEnd)),
    );
    return _masked(next);
  }

  void _toggle() {
    final value = widget.controller.value.copyWith(
      selection: _display.selection,
    );
    setState(() {
      _visible = !_visible;
      _display.value = _visible ? value : _masked(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _display,
      enabled: widget.enabled,
      obscureText: !_visible,
      obscuringCharacter: '*',
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      inputFormatters: [TextInputFormatter.withFunction(_edit)],
      onChanged: (_) => widget.onChanged?.call(),
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.label == null ? 'Nhập mật khẩu' : null,
        suffixIcon: IconButton(
          tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
          onPressed: widget.enabled ? _toggle : null,
          icon: Icon(
            _visible ? Icons.visibility : Icons.visibility_off,
            size: 20,
            color: AppColors.textMuted,
          ),
        ),
      ),
      validator: (_) {
        final password = widget.controller.text;
        if (widget.validator case final validate?) return validate(password);
        return password.isEmpty ? 'Vui lòng nhập mật khẩu' : null;
      },
    );
  }
}
