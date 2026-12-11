enum TemplateField {
  firstName('firstName', 'First name', 'Avery'),
  lastName('lastName', 'Last name', 'Morgan'),
  fullName('fullName', 'Full name', 'Avery Morgan'),
  company('company', 'Company', 'Acme'),
  role('role', 'Role', 'Designer'),
  geo('geo', 'GEO', 'United Kingdom, London');

  const TemplateField(this.key, this.label, this.example);
  final String key;
  final String label;
  final String example;
}

class TemplatePart {
  const TemplatePart.text(this.value) : field = null;
  const TemplatePart.field(this.field) : value = '';
  final String value;
  final TemplateField? field;
}

class EmailTemplate {
  const EmailTemplate({
    this.id = '',
    required this.name,
    required this.subject,
    required this.category,
    required this.body,
    this.bodyHtml,
    this.createdAt,
    this.updatedAt,
  });
  final String id;
  final String name;
  final String subject;
  final String category;
  final List<TemplatePart> body;
  final String? bodyHtml;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}
