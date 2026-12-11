import 'package:flutter_test/flutter_test.dart';
import 'package:mastery_email/features/templates/domain/email_template.dart';
import 'package:mastery_email/features/templates/presentation/rich_body_common.dart';

void main() {
  test('legacy text and fields become escaped HTML with stable field keys', () {
    final controller = RichBodyController([
      const TemplatePart.text('<Hello>\n'),
      const TemplatePart.field(TemplateField.firstName),
    ], null);
    expect(controller.html, contains('&lt;Hello&gt;<br>'));
    expect(controller.html, contains('data-template-field="firstName"'));
    expect(controller.parts.last.field, TemplateField.firstName);
    controller.dispose();
  });
  test('editor changes retain formatted HTML and typed fields', () {
    final controller = RichBodyController([], null);
    controller.update(
      '{"html":"<b>Hello</b>","parts":[{"type":"text","value":"Hello "},{"type":"field","key":"company"}]}',
    );
    expect(controller.html, '<b>Hello</b>');
    expect(controller.parts.first.value, 'Hello ');
    expect(controller.parts.last.field, TemplateField.company);
    controller.dispose();
  });
}
