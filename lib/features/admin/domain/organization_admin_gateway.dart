import 'package:flutter/foundation.dart';

@immutable
class OrganizationMembership {
  const OrganizationMembership({
    required this.id,
    required this.name,
    required this.slug,
    required this.employeeId,
    required this.role,
  });

  final String id;
  final String name;
  final String slug;
  final String employeeId;
  final String role;

  bool get canReviewRequests => role == 'owner' || role == 'admin';
}

@immutable
class OrganizationDepartment {
  const OrganizationDepartment({
    required this.id,
    required this.code,
    required this.name,
    required this.isActive,
  });

  final String id;
  final String code;
  final String name;
  final bool isActive;
}

@immutable
class OrganizationMember {
  const OrganizationMember({
    required this.userId,
    required this.name,
    required this.email,
    required this.employeeId,
    required this.role,
    required this.status,
    this.departmentId,
    this.departmentCode,
    this.departmentName,
    this.departmentIsActive,
  });

  final String userId;
  final String name;
  final String email;
  final String employeeId;
  final String role;
  final String status;
  final String? departmentId;
  final String? departmentCode;
  final String? departmentName;
  final bool? departmentIsActive;
}

@immutable
class OrganizationJoinRequest {
  const OrganizationJoinRequest({
    required this.id,
    required this.employeeId,
    required this.status,
    this.name,
    this.email,
    this.organizationId,
    this.organizationName,
    this.organizationSlug,
    this.approvedRole,
    this.createdAt,
  });

  final int id;
  final String employeeId;
  final String status;
  final String? name;
  final String? email;
  final String? organizationId;
  final String? organizationName;
  final String? organizationSlug;
  final String? approvedRole;
  final DateTime? createdAt;
}

@immutable
class OrganizationMembershipAuditEvent {
  const OrganizationMembershipAuditEvent({
    required this.id,
    required this.action,
    required this.actorUserId,
    required this.actorName,
    required this.subjectUserId,
    required this.subjectName,
    required this.createdAt,
    this.before,
    this.after,
  });

  final int id;
  final String action;
  final String actorUserId;
  final String actorName;
  final String subjectUserId;
  final String subjectName;
  final DateTime createdAt;
  final Map<String, Object?>? before;
  final Map<String, Object?>? after;
}

@immutable
class OrganizationMembershipAuditPage {
  const OrganizationMembershipAuditPage({
    required this.events,
    this.nextBeforeId,
  });

  final List<OrganizationMembershipAuditEvent> events;
  final int? nextBeforeId;
}

abstract interface class OrganizationAdminGateway {
  Future<List<OrganizationMembership>> organizations();

  Future<List<OrganizationMember>> members(String organizationId);

  Future<List<OrganizationDepartment>> departments(String organizationId);

  Future<void> createDepartment({
    required String organizationId,
    required String code,
    required String name,
  });

  Future<void> updateDepartment({
    required String organizationId,
    required String departmentId,
    String? code,
    String? name,
    bool? isActive,
  });

  Future<void> updateMemberDepartment({
    required String organizationId,
    required String userId,
    required String? departmentId,
  });

  Future<OrganizationMembershipAuditPage> membershipAudit(
    String organizationId, {
    int limit = 50,
    int? beforeId,
  });

  Future<void> updateMemberRole({
    required String organizationId,
    required String userId,
    required String role,
  });

  Future<void> removeMember({
    required String organizationId,
    required String userId,
  });

  Future<List<OrganizationJoinRequest>> pendingRequests(
    String organizationId,
  );

  Future<List<OrganizationJoinRequest>> myRequests();

  Future<OrganizationJoinRequest> requestMembership({
    required String organizationSlug,
    required String employeeId,
  });

  Future<void> approveRequest({
    required String organizationId,
    required int requestId,
    required String role,
  });

  Future<void> rejectRequest({
    required String organizationId,
    required int requestId,
  });

  void close();
}

class OrganizationAdminApiException implements Exception {
  const OrganizationAdminApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.details = const <String, Object?>{},
    this.correlationId,
  });

  final int statusCode;
  final String code;
  final String message;
  final Map<String, Object?> details;
  final String? correlationId;

  @override
  String toString() => message;
}
