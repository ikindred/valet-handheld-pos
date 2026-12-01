import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:valet_handheld_pos/core/time/philippine_time.dart';
import 'package:valet_handheld_pos/data/remote/transactions_api.dart';
import 'package:valet_handheld_pos/data/services/check_in_sync_payload.dart';

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://localhost:8000');
  });

  test('check-in queue preserves the selected time as a UTC instant', () {
    final selected = DateTime(2026, 9, 21, 14, 38);

    final payload = checkInSyncQueuePayload(
      localTicketId: 'TKT-1',
      signaturePath: '',
      slotId: 'slot-1',
      contactNumber: '',
      valetType: 'standard_valet',
      vehicle: const {'plate_number': 'ABC123'},
      belongings: const [],
      damages: const [],
      vrNo: 'VR-1',
      timeIn: selected,
    );

    expect(payload['time_in'], '2026-09-21T06:38:00.000Z');
  });

  test('check-in-time correction sends the selected UTC instant', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final api = TransactionsApi(dio);

    await api.updateCheckInTime(
      token: 'token',
      transactionId: 'server-id',
      timeIn: DateTime(2026, 9, 21, 14, 38),
    );

    expect(adapter.request?.method, 'PATCH');
    expect(
      adapter.request?.path,
      contains('/transactions/server-id/check-in-time'),
    );
    expect(adapter.request?.data, {'time_in': '2026-09-21T06:38:00.000Z'});
  });

  test('future check-in times are rejected', () {
    final now = DateTime(2026, 9, 21, 14, 38);
    expect(
      PhilippineTime.isFutureWallTime(DateTime(2026, 9, 21, 14, 39), now: now),
      isTrue,
    );
    expect(PhilippineTime.isFutureWallTime(now, now: now), isFalse);
  });

  test('changing the date preserves the selected time', () {
    final current = DateTime(2026, 9, 22, 7, 14);

    expect(
      PhilippineTime.replaceWallDate(current, DateTime(2026, 9, 21)),
      DateTime(2026, 9, 21, 7, 14),
    );
  });

  test('changing the time preserves the selected date', () {
    final current = DateTime(2026, 9, 22, 7, 14);

    expect(
      PhilippineTime.replaceWallTime(current, hour: 15, minute: 45),
      DateTime(2026, 9, 22, 15, 45),
    );
  });
}

class _RecordingAdapter implements HttpClientAdapter {
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      jsonEncode({'id': 'server-id', 'time_in': options.data['time_in']}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
