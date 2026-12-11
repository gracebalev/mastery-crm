import 'package:material_ui/material_ui.dart';

import '../domain/email_template.dart';

// Each field occupies exactly one UTF-16 code unit, so selection and deletion
// always operate on the whole field. Firestore stores field keys, not markers.
class TemplateBodyController extends TextEditingController {
  TemplateBodyController(List<TemplatePart> parts)
    : super(text: _encode(parts));
  static const _base = 0xe000;
  static String _encode(List<TemplatePart> parts) => parts
      .map(
        (p) => p.field == null
            ? p.value
            : String.fromCharCode(_base + p.field!.index),
      )
      .join();
  List<TemplatePart> get parts {
    final result = <TemplatePart>[];
    final buffer = StringBuffer();
    void flush() {
      if (buffer.isNotEmpty) {
        result.add(TemplatePart.text(buffer.toString()));
        buffer.clear();
      }
    }

    for (final unit in text.codeUnits) {
      final index = unit - _base;
      if (index >= 0 && index < TemplateField.values.length) {
        flush();
        result.add(TemplatePart.field(TemplateField.values[index]));
      } else {
        buffer.writeCharCode(unit);
      }
    }
    flush();
    return result;
  }

  void insertField(TemplateField field) {
    final selection = this.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final next = text.replaceRange(
      start,
      end,
      String.fromCharCode(_base + field.index),
    );
    value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + 1),
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final spans = <InlineSpan>[];
    for (final part in parts) {
      if (part.field == null) {
        spans.add(TextSpan(text: part.value));
      } else {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xffeee7ff),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                part.field!.label,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xff7048c7),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      }
    }
    return TextSpan(style: style, children: spans);
  }
}
