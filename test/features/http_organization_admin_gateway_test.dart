import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/admin/domain/organization_admin_gateway.dart';
import 'package:phakphum_calendar/features/admin/infrastructure/http_organization_admin_gateway.dart';

void main() {
  group('HttpOrganizationAdminGateway request correlation', () {
    test('sends the authenticated request ID and returns server correlation on errors', () async {
      late http.Request captured;
      final gateway = HttpOrganizationAdminGateway(
        baseUrl: 'https://calendar.example.test',
        idToken: () async => 'google-token',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'request_id': 'server-request-123',
              'error': {
                'code': 'organization_forbidden',
                'message': 'Active organization membership is required.',
              },
            }),
            403,
            headers: {'x-request-id': 'server-request-123'},
          );
        }),
      );

      await expectLater(
        gateway.organizations(),
        throwsA(
          isA<OrganizationAdminApiException>()
              .having((error) => error.statusCode, 'statusCode', 403)
              .having((error) => error.code, 'code', 'organization_forbidden')
              .having(
                (error) => error.correlationId,
                'correlationId',
                'server-request-123',
              ),
        ),
      );

      expect(captured.method, 'GET');
      expect(
        captured.url,
        Uri.parse('https://calendar.example.test/api/v1/organizations'),
      );
      expect(captured.headers['authorization'], 'Bearer google-token');
      expect(captured.headers['x-request-id'], isNotEmpty);
      gateway.close();
    });

    test('preserves the generated request ID when a write has an ambiguous transport failure', () async {
      String? sentRequestId;
      final gateway = HttpOrganizationAdminGateway(
        baseUrl: 'https://calendar.example.test',
        idToken: () async => 'google-token',
        client: MockClient((request) async {
          sentRequestId = request.headers['x-request-id'];
          throw const SocketException('connection closed after request send');
        }),
      );

      await expectLater(
        gateway.createDepartment(
          organizationId: 'org-1',
          code: 'RAD',
          name: 'Radiology',
        ),
        throwsA(
          isA<OrganizationAdminApiException>()
              .having((error) => error.statusCode, 'statusCode', 0)
              .having((error) => error.code, 'code', 'network_error')
              .having(
                (error) => error.correlationId,
                'correlationId',
                isNotEmpty,
              ),
        ),
      );

      expect(sentRequestId, isNotEmpty);
      gateway.close();
    });
  });
}
