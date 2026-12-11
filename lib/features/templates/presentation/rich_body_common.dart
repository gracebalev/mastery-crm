import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/email_template.dart';

class RichBodyController extends ChangeNotifier {
  RichBodyController(List<TemplatePart> parts, String? storedHtml)
    : parts = List.of(parts),
      html = storedHtml ?? _legacyHtml(parts),
      hasRichContent = storedHtml != null;
  String html;
  List<TemplatePart> parts;
  bool hasRichContent;
  void Function(TemplateField)? insertAction;
  static String _legacyHtml(List<TemplatePart> parts) => parts
      .map(
        (p) => p.field == null
            ? const HtmlEscape().convert(p.value).replaceAll('\n', '<br>')
            : '<span data-template-field="${p.field!.key}" contenteditable="false">${const HtmlEscape().convert(p.field!.label)}</span>',
      )
      .join();
  void insertField(TemplateField field) => insertAction?.call(field);
  void updatePlain(List<TemplatePart> value) {
    parts = List.of(value);
    html = _legacyHtml(parts);
    notifyListeners();
  }

  void update(String value) {
    final data = jsonDecode(value) as Map<String, dynamic>;
    html = data['html'] as String;
    parts = (data['parts'] as List).map((part) {
      final p = part as Map<String, dynamic>;
      if (p['type'] == 'field') {
        return TemplatePart.field(
          TemplateField.values.firstWhere((f) => f.key == p['key']),
        );
      }
      return TemplatePart.text(p['value'] as String);
    }).toList();
    hasRichContent = true;
    notifyListeners();
  }
}
