import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/features/check_in/models/check_in_response.dart';

void main() {
  group('CheckInResponse', () {
    test('reads the server UUID from transaction_id', () {
      final response = CheckInResponse.fromJson(const {
        'transaction_id': 'server-uuid-1',
        'ticket_number': 'TKT-260922-TEST-090000',
        'qr_code': 'TKT-260922-TEST-090000',
      });

      expect(response.id, 'server-uuid-1');
    });

    test('reads the server UUID from server_transaction_id', () {
      final response = CheckInResponse.fromJson(const {
        'server_transaction_id': 'server-uuid-2',
        'ticket_number': 'TKT-260922-TEST-090001',
      });

      expect(response.id, 'server-uuid-2');
    });
  });
}
