import 'package:flutter/material.dart';

enum SupportCategory {
  suggestion,
  bug,
  question;

  String get key => name;

  String get labelAr => switch (this) {
        SupportCategory.suggestion => 'اقتراح جديد',
        SupportCategory.bug => 'مشكلة تقنية',
        SupportCategory.question => 'استفسار عام',
      };

  String get emoji => switch (this) {
        SupportCategory.suggestion => '💡',
        SupportCategory.bug => '🐞',
        SupportCategory.question => '💬',
      };

  IconData get icon => switch (this) {
        SupportCategory.suggestion => Icons.lightbulb_rounded,
        SupportCategory.bug => Icons.bug_report_rounded,
        SupportCategory.question => Icons.chat_bubble_outline_rounded,
      };

  static SupportCategory fromKey(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'bug' => SupportCategory.bug,
      'question' => SupportCategory.question,
      _ => SupportCategory.suggestion,
    };
  }
}

enum SupportTicketStatus {
  pending,
  replied,
  closed;

  String get labelAr => switch (this) {
        SupportTicketStatus.pending => 'بانتظار رد الإدارة',
        SupportTicketStatus.replied => 'تم الرد',
        SupportTicketStatus.closed => 'مغلقة',
      };

  static SupportTicketStatus fromKey(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'replied' => SupportTicketStatus.replied,
      'closed' => SupportTicketStatus.closed,
      _ => SupportTicketStatus.pending,
    };
  }
}

class SupportTicket {
  final String id;
  final String shortId;
  final SupportCategory category;
  final String subject;
  final String message;
  final SupportTicketStatus status;
  final String? adminReply;
  final String appVersion;
  final String deviceModel;
  final DateTime? createdAt;
  final DateTime? repliedAt;
  final DateTime? closedAt;

  const SupportTicket({
    required this.id,
    required this.shortId,
    required this.category,
    required this.subject,
    required this.message,
    required this.status,
    this.adminReply,
    this.appVersion = '',
    this.deviceModel = '',
    this.createdAt,
    this.repliedAt,
    this.closedAt,
  });

  bool get isPending => status == SupportTicketStatus.pending;

  bool get hasReply => adminReply != null && adminReply!.trim().isNotEmpty;

  factory SupportTicket.fromMap(Map<String, dynamic> map) {
    return SupportTicket(
      id: map['id']?.toString() ?? '',
      shortId: map['short_id']?.toString() ?? '',
      category: SupportCategory.fromKey(map['category']?.toString()),
      subject: map['subject']?.toString() ?? '',
      message: map['message']?.toString() ?? '',
      status: SupportTicketStatus.fromKey(map['status']?.toString()),
      adminReply: map['admin_reply']?.toString(),
      appVersion: map['app_version']?.toString() ?? '',
      deviceModel: map['device_model']?.toString() ?? '',
      createdAt: _parseDate(map['created_at']),
      repliedAt: _parseDate(map['replied_at']),
      closedAt: _parseDate(map['closed_at']),
    );
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString())?.toLocal();
  }
}
