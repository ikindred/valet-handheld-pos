import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/data/services/batch_check_in_payload.dart';
import 'package:valet_handheld_pos/data/services/check_in_sync_payload.dart';

void main() {
  group('expressCheckInSyncQueuePayload', () {
    test('includes parking_type when provided', () {
      final payload = expressCheckInSyncQueuePayload(
        localTicketId: 'TKT-1',
        ticketNumber: 'TKT-1',
        plateNumber: 'BFI8497',
        amount: 150,
        vrNo: 'EP346890',
        parkingType: ' VP ',
      );

      expect(payload['parking_type'], 'VP');
      expect(payload['is_express_cashier'], isTrue);
      expect(payload['amount'], 150);
    });

    test('omits parking_type when blank', () {
      final payload = expressCheckInSyncQueuePayload(
        localTicketId: 'TKT-1',
        ticketNumber: 'TKT-1',
        plateNumber: 'BFI8497',
        amount: 100,
        vrNo: 'EP346890',
        parkingType: '   ',
      );

      expect(payload.containsKey('parking_type'), isFalse);
    });
  });

  group('expressCheckInApiItem', () {
    test('includes parking_type when provided', () {
      final item = expressCheckInApiItem(
        ticketNumber: 'TKT-1',
        plateNumber: 'bfi 8497',
        amount: 200,
        vrNo: 'EP346890',
        parkingType: 'VP',
      );

      expect(item['parking_type'], 'VP');
      expect(item['amount'], 200);
      expect(item['vehicle'], <String, dynamic>{'plate_number': 'BFI8497'});
    });

    test('maps queued express payload including parking_type', () async {
      final item = await checkInQueuePayloadToApiItem(<String, dynamic>{
        'local_ticket_id': 'TKT-1',
        'ticket_number': 'TKT-1',
        'is_express_cashier': true,
        'plate_number': 'BFI8497',
        'amount': 50,
        'vr_no': 'EP346890',
        'parking_type': 'VP',
      }, voidRequested: false);

      expect(item['parking_type'], 'VP');
      expect(item['amount'], 50);
      expect(item['vr_no'], 'EP346890');
    });
  });

  group('standard check-in optional signature', () {
    test('omits signature_path when blank', () {
      final payload = checkInSyncQueuePayload(
        localTicketId: 'TKT-1',
        signaturePath: '  ',
        slotId: 'slot-uuid',
        contactNumber: '',
        valetType: 'standard_valet',
        vehicle: const <String, dynamic>{'plate_number': 'ABC1234'},
        belongings: const [],
        damages: const [],
        vrNo: 'VR-1',
        timeIn: DateTime(2026, 9, 21, 14, 38),
      );

      expect(payload.containsKey('signature_path'), isFalse);
      expect(payload.containsKey('contact_number'), isFalse);
    });

    test('omits signature_base64 when queued path is missing', () async {
      final item = await checkInQueuePayloadToApiItem(<String, dynamic>{
        'local_ticket_id': 'TKT-1',
        'ticket_number': 'TKT-1',
        'slot_id': 'slot-uuid',
        'contact_number': '',
        'valet_type': 'standard_valet',
        'vehicle': <String, dynamic>{'plate_number': 'ABC1234'},
        'belongings': <String>[],
        'damages': <Map<String, dynamic>>[],
        'vr_no': 'VR-1',
      }, voidRequested: false);

      expect(item.containsKey('signature_base64'), isFalse);
      expect(item['vr_no'], 'VR-1');
      expect(item['slot_id'], 'slot-uuid');
    });
  });
}
