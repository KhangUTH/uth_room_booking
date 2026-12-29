part of 'booking_confirmation_sheet.dart';

class _StudentCountField extends StatefulWidget {
  const _StudentCountField({
    required this.onEdited,
    required this.controller,
    required this.minimum,
    required this.maximum,
  });
  final TextEditingController controller;
  final int minimum;
  final VoidCallback onEdited;
  final int maximum;

  @override
  State<_StudentCountField> createState() => _StudentCountFieldState();
}

class _StudentCountFieldState extends State<_StudentCountField> {
  final _countFocus = FocusNode();
  late final _countChanges = Listenable.merge([widget.controller, _countFocus]);

  @override
  void initState() {
    super.initState();
    _countFocus.addListener(_selectCountOnFocus);
  }

  @override
  void dispose() {
    _countFocus.dispose();
    super.dispose();
  }

  void _selectCountOnFocus() {
    if (!_countFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_countFocus.hasFocus) return;
      final selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.controller.text.length,
      );
      if (widget.controller.selection != selection) {
        widget.controller.selection = selection;
      }
    });
  }

  String? _validateCount(String? value) {
    final count = int.tryParse(value ?? '');
    if (count == null || count < widget.minimum) {
      return 'Cần ít nhất ${widget.minimum} sinh viên';
    }
    if (count > widget.maximum) return 'Vượt sức chứa của phòng';
    return null;
  }

  void _stepCount(int delta) {
    final count = int.tryParse(widget.controller.text) ?? widget.minimum;
    final next = count < widget.minimum && delta > 0
        ? widget.minimum
        : count + delta;
    if (next >= widget.minimum && next <= widget.maximum && next <= 99) {
      widget.onEdited();
      widget.controller.text = '$next';
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 22),
      Row(
        spacing: 6,
        children: [
          const Icon(Icons.group_outlined, size: 16, color: _teal),
          const Expanded(
            child: Text(
              'SỐ SINH VIÊN',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.2,
                letterSpacing: .3,
                color: Color(0xFF4A6B6B),
              ),
            ),
          ),
          Text(
            '${widget.minimum}–${widget.maximum}',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
        ],
      ),
      const SizedBox(height: 10),
      ListenableBuilder(
        listenable: _countChanges,
        child: TextFormField(
          controller: widget.controller,
          focusNode: _countFocus,
          selectAllOnFocus: false,
          keyboardType: TextInputType.number,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          textAlign: TextAlign.center,
          textAlignVertical: TextAlignVertical.center,
          cursorColor: _teal,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.15,
            letterSpacing: 0,
            color: _ink,
          ),
          decoration: const InputDecoration(
            isDense: true,
            filled: false,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
          ),
          errorBuilder: (_, _) => const SizedBox.shrink(),
          validator: _validateCount,
          onChanged: (_) => widget.onEdited(),
        ),
        builder: (context, field) {
          final count = int.tryParse(widget.controller.text) ?? 0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFEFEFE), Color(0xFFEEF7FB)],
                    stops: [.35, 1],
                  ),
                  border: Border.all(color: _outline),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    _stepButton(
                      Icons.remove,
                      'Giảm số người',
                      count > widget.minimum ? () => _stepCount(-1) : null,
                    ),
                    Expanded(
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: _countFocus.hasFocus
                              ? Colors.white
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: _countFocus.hasFocus
                              ? Border.all(color: _teal, width: 2)
                              : null,
                        ),
                        child: Center(child: field),
                      ),
                    ),
                    _stepButton(
                      Icons.add,
                      'Tăng số người',
                      count < widget.maximum && count < 99
                          ? () => _stepCount(1)
                          : null,
                    ),
                  ],
                ),
              ),
              if (_validateCount(widget.controller.text) case final error?) ...[
                const SizedBox(height: 6),
                Text(
                  error,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    color: Color(0xFFD64545),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ],
  );

  Widget _stepButton(IconData icon, String tooltip, VoidCallback? onTap) =>
      _PressScale(
        enabled: onTap != null,
        child: SizedBox.square(
          dimension: 44,
          child: IconButton(
            onPressed: onTap,
            tooltip: tooltip,
            style: IconButton.styleFrom(
              backgroundColor: _chipColor,
              foregroundColor: _chipInk,
              disabledBackgroundColor: _chipColor.withValues(alpha: .5),
              disabledForegroundColor: _chipInk.withValues(alpha: .35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: Icon(icon),
          ),
        ),
      );
}
