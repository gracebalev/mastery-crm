import 'email_template.dart';

abstract interface class TemplateRepository {
  Future<List<EmailTemplate>> loadTemplates();
  Future<String> saveTemplate(EmailTemplate template);
  Future<void> deleteTemplate(String id);
}
