import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/config/app_config.dart';
import 'package:valet_handheld_pos/features/express_cashier/state/express_cashier_state.dart';

void main() {
  group('transactionAmountAdjustUrl', () {
    test('builds PATCH amount path with encoded id', () {
      final url = AppConfig.transactionAmountAdjustUrl('TKT-260720-1C7A-134546');
      expect(
        url.endsWith('/api/v1/transactions/TKT-260720-1C7A-134546/amount'),
        isTrue,
      );
    });
  });

  group('ExpressCashierTransaction.canAdjustAmount', () {
    ExpressCashierTransaction tx({
      String status = 'completed',
      String syncStatus = 'synced',
      String? serverTicketId = 'server-1',
      bool includedInCloseCash = false,
    }) {
      return ExpressCashierTransaction(
        ticketId: 'TKT-1',
        plateNumber: 'BFI8497',
        amount: 150,
        syncStatus: syncStatus,
        status: status,
        checkInAt: '2026-07-20T05:46:00.000Z',
        createdAt: '2026-07-20T05:46:00.000Z',
        serverTicketId: serverTicketId,
        includedInCloseCash: includedInCloseCash,
      );
    }

    test('allows synced active tickets', () {
      expect(tx().canAdjustAmount, isTrue);
    });

    test('allows pending unsynced tickets for offline queue', () {
      expect(
        tx(syncStatus: 'pending', serverTicketId: null).canAdjustAmount,
        isTrue,
      );
    });

    test('blocks voided tickets', () {
      expect(tx(status: 'void').canAdjustAmount, isFalse);
    });

    test('blocks close-cash tickets', () {
      expect(tx(includedInCloseCash: true).canAdjustAmount, isFalse);
    });
  });
}
