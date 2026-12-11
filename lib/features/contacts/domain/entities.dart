class Company {
  const Company({
    required this.id,
    required this.name,
    this.domain,
    required this.createdAt,
    required this.updatedAt,
  });
  final String id;
  final String name;
  final String? domain;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class ContactEmail {
  const ContactEmail({required this.id, required this.address, this.label});
  final String id;
  final String address;
  final String? label;
}

enum ContactPriority {
  unassigned('unassigned', 'Unassigned'),
  actionFirst('actionFirst', 'ACTION FIRST'),
  actionSecond('actionSecond', 'ACTION SECOND'),
  actionThird('actionThird', 'ACTION THIRD');

  const ContactPriority(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static ContactPriority fromStorage(Object? value) => values.firstWhere(
    (priority) => priority.storageValue == value,
    orElse: () => unassigned,
  );

  static ContactPriority fromLabel(String value) {
    final normalized = value.trim().toLowerCase().replaceAll(
      RegExp(r'[ _-]+'),
      '',
    );
    return values.firstWhere(
      (priority) =>
          priority.label.toLowerCase().replaceAll(' ', '') == normalized ||
          priority.storageValue.toLowerCase() == normalized,
      orElse: () => unassigned,
    );
  }
}

class Contact {
  const Contact({
    required this.id,
    required this.companyId,
    required this.firstName,
    required this.lastName,
    required this.emails,
    this.primaryEmailId,
    this.role,
    this.geo,
    this.linkedinUrl,
    this.sourceEventId,
    String? source,
    String? sourceNote,
    this.segments = const [],
    this.isConnected = false,
    this.priority = ContactPriority.unassigned,
    this.canReceiveCampaignEmails = false,
    required this.createdAt,
    required this.updatedAt,
  }) : sourceNote = sourceNote ?? source;
  final String id;
  final String companyId;
  final String firstName;
  final String lastName;
  final List<ContactEmail> emails;
  final String? primaryEmailId;
  final String? role;
  final String? geo;
  final String? linkedinUrl;
  final String? sourceEventId;
  final String? sourceNote;
  String? get source => sourceNote;
  final List<String> segments;
  final bool isConnected;
  final ContactPriority priority;
  final bool canReceiveCampaignEmails;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get fullName => '$firstName $lastName'.trim();
  ContactEmail? get primaryEmail {
    for (final email in emails) {
      if (email.id == primaryEmailId) return email;
    }
    return null;
  }

  bool get hasPrimaryEmail => primaryEmail != null;

  Contact copyWith({
    String? sourceEventId,
    bool? isConnected,
    ContactPriority? priority,
  }) => Contact(
    id: id,
    companyId: companyId,
    firstName: firstName,
    lastName: lastName,
    emails: emails,
    primaryEmailId: primaryEmailId,
    role: role,
    geo: geo,
    linkedinUrl: linkedinUrl,
    sourceEventId: sourceEventId ?? this.sourceEventId,
    sourceNote: sourceNote,
    segments: segments,
    isConnected: isConnected ?? this.isConnected,
    priority: priority ?? this.priority,
    canReceiveCampaignEmails: canReceiveCampaignEmails,
    createdAt: createdAt,
    updatedAt: DateTime.now().toUtc(),
  );
}

String normalizeEmail(String value) => value.trim().toLowerCase();

({String firstName, String lastName}) splitFullName(String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  return (
    firstName: parts.isEmpty ? '' : parts.first,
    lastName: parts.length > 1 ? parts.skip(1).join(' ') : '',
  );
}
