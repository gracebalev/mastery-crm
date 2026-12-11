import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/email_template.dart';
import '../domain/template_repository.dart';

class FirestoreTemplateRepository implements TemplateRepository {
  FirestoreTemplateRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;
  CollectionReference<Map<String, dynamic>> get _items =>
      _db.collection('emailTemplates');

  @override
  Future<List<EmailTemplate>> loadTemplates() async {
    final snapshot = await _items.get();
    final result =
        snapshot.docs.map((doc) {
          final d = doc.data();
          final parts = <TemplatePart>[];
          for (final item in (d['body'] as List? ?? const [])) {
            if (item is! Map) {
              throw const FormatException('Invalid template body');
            }
            if (item['type'] == 'text' && item['value'] is String) {
              parts.add(TemplatePart.text(item['value'] as String));
            } else if (item['type'] == 'field') {
              final matches = TemplateField.values.where(
                (field) => field.key == item['key'],
              );
              if (matches.isEmpty) {
                throw FormatException('Unknown template field: ${item['key']}');
              }
              parts.add(TemplatePart.field(matches.first));
            } else {
              throw const FormatException('Invalid template body element');
            }
          }
          return EmailTemplate(
            id: doc.id,
            name: d['name'] as String? ?? '',
            subject: d['subject'] as String? ?? '',
            category: d['category'] as String? ?? 'Marketing',
            body: parts,
            bodyHtml: d['bodyHtml'] as String?,
            createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
            updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
          );
        }).toList()..sort(
          (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
            a.updatedAt ?? DateTime(1970),
          ),
        );
    return result;
  }

  @override
  Future<String> saveTemplate(EmailTemplate template) async {
    if (template.name.trim().isEmpty) {
      throw StateError('Template name is required');
    }
    final ref = template.id.isEmpty ? _items.doc() : _items.doc(template.id);
    final data = <String, dynamic>{
      'name': template.name.trim(),
      'subject': template.subject,
      'category': template.category,
      'body': template.body
          .map(
            (p) => p.field == null
                ? {'type': 'text', 'value': p.value}
                : {'type': 'field', 'key': p.field!.key},
          )
          .toList(),
      'bodyHtml': template.bodyHtml,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (template.id.isEmpty) data['createdAt'] = FieldValue.serverTimestamp();
    await ref.set(data, SetOptions(merge: true));
    return ref.id;
  }

  @override
  Future<void> deleteTemplate(String id) => _items.doc(id).delete();
}
