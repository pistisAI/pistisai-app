import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_wire.dart';

void main() {
  test('paths and the upload cap match the wire contract', () {
    expect(ConnectorWirePaths.CONNECTORS_PATH, 'v1/connectors');
    expect(ConnectorWirePaths.CONNECTOR_SEARCH_PATH, 'v1/connectors/search');
    expect(ConnectorWirePaths.CONNECTOR_SCHEMAS_PATH, 'v1/connectors/schemas');
    expect(ConnectorWirePaths.CONNECTOR_EXECUTE_PATH, 'v1/connectors/execute');
    expect(ConnectorWirePaths.CONNECTOR_CONNECTIONS_PATH,
        'v1/connectors/connections');
    expect(
        ConnectorWirePaths.CONNECTOR_ACCOUNTS_PATH, 'v1/connectors/accounts');
    expect(ConnectorWirePaths.CONNECTOR_FILE_UPLOAD_PATH,
        'v1/connectors/files/upload');
    expect(ConnectorWirePaths.CONNECTOR_FILE_MAX_BYTES, 20 * 1024 * 1024);
  });

  test('single-call errors keep family and HTTP status', () {
    expect(
      singleCallExecuteFailures['TOOL_NOT_ALLOWED'],
      const SingleCallExecuteFailure(ErrorFamily.product, 403),
    );
    expect(
      singleCallExecuteFailures['CONNECTION_REQUIRED'],
      const SingleCallExecuteFailure(ErrorFamily.product, 409),
    );
    expect(
      singleCallExecuteFailures['CONNECTION_EXPIRED'],
      const SingleCallExecuteFailure(ErrorFamily.product, 409),
    );
    expect(
      singleCallExecuteFailures['ALIAS_REQUIRED'],
      const SingleCallExecuteFailure(ErrorFamily.product, 422),
    );
    expect(
      singleCallExecuteFailures['ALIAS_UNKNOWN'],
      const SingleCallExecuteFailure(ErrorFamily.product, 422),
    );
    expect(
      singleCallExecuteFailures['INVALID_ARGUMENTS'],
      const SingleCallExecuteFailure(ErrorFamily.product, 422),
    );
    expect(
      singleCallExecuteFailures['TOOL_NOT_FOUND'],
      const SingleCallExecuteFailure(ErrorFamily.product, 404),
    );
    expect(
      singleCallExecuteFailures['PROVIDER_ERROR'],
      const SingleCallExecuteFailure(ErrorFamily.backend, 502),
    );
    expect(
      singleCallExecuteFailures['PROVIDER_RATE_LIMITED'],
      const SingleCallExecuteFailure(ErrorFamily.backend, 429),
    );

    expect(
        renderConnectorErrorCode('FUTURE_GATEWAY_CODE'), 'FUTURE_GATEWAY_CODE');
    expect(singleCallHttpStatus('FUTURE_GATEWAY_CODE'), isNull);
    expect(singleCallErrorFamily('FUTURE_GATEWAY_CODE'), isNull);
  });

  test('the legacy array envelope is HTTP 200 for its four codes only', () {
    expect(legacyArrayEnvelopeCodes, {
      'TOOL_NOT_ALLOWED',
      'CONNECTION_REQUIRED',
      'TOOL_NOT_FOUND',
      'PROVIDER_ERROR',
    });
    expect(legacyArrayEnvelopeHttpStatus, 200);
    for (final code in legacyArrayEnvelopeCodes) {
      expect(
        httpStatusForConnectorError(code, legacyArrayEnvelope: true),
        200,
      );
      expect(
        httpStatusForConnectorError(code, legacyArrayEnvelope: false),
        isNot(200),
      );
    }
    expect(
      httpStatusForConnectorError(
        'ALIAS_REQUIRED',
        legacyArrayEnvelope: true,
      ),
      200,
    );
    expect(
      httpStatusForConnectorError(
        'ALIAS_REQUIRED',
        legacyArrayEnvelope: false,
      ),
      422,
    );
  });

  test('return targets and initiators reject values outside the literal', () {
    expect(ConnectorReturnTarget.parse('hermes-desktop'),
        ConnectorReturnTarget.hermesDesktop);
    expect(ConnectorReturnTarget.parse('hermes-desktop-dev'),
        ConnectorReturnTarget.hermesDesktopDev);
    expect(ConnectorReturnTarget.parse('portal'), ConnectorReturnTarget.portal);
    expect(ConnectorReturnTarget.parse('pistisai'), isNull);

    expect(
        ConnectorInitiator.parse('agent_tool'), ConnectorInitiator.agentTool);
    expect(ConnectorInitiator.parse('desktop_page'),
        ConnectorInitiator.desktopPage);
    expect(
        ConnectorInitiator.parse('card_retry'), ConnectorInitiator.cardRetry);
    expect(ConnectorInitiator.parse('wizard'), isNull);
  });

  test('availability fails closed when the config is malformed', () {
    expect(connectorAvailabilityOpen(null), isFalse);
    expect(connectorAvailabilityOpen('yes'), isFalse);
    expect(connectorAvailabilityOpen(<Object>[]), isFalse);
    expect(connectorAvailabilityOpen(<String, Object?>{}), isFalse);
    expect(
      connectorAvailabilityOpen(<String, Object?>{'available': 'yes'}),
      isFalse,
    );
    expect(connectorAvailabilityOpen(false), isFalse);
    expect(
      connectorAvailabilityOpen(<String, Object?>{'available': false}),
      isFalse,
    );
    expect(connectorAvailabilityOpen(true), isTrue);
    expect(
      connectorAvailabilityOpen(<String, Object?>{
        'available': true,
        'future_gateway_field': 1,
      }),
      isTrue,
    );
  });

  test('results correlate by position and keep unknown fields', () {
    final broken = CorrelatedConnectorResults.parse(
      <String, Object?>{'results': <Object>[]},
    );
    expect(broken.failedClosed, isTrue);
    expect(broken.byPosition, isEmpty);

    final batch = CorrelatedConnectorResults.parse(<Object?>[
      <String, Object?>{'name': 'first', 'index': 1, 'extra': 'kept'},
      <String, Object?>{'name': 'second', 'index': 0},
      'malformed',
    ]);
    expect(batch.failedClosed, isFalse);
    expect(batch.byPosition, hasLength(3));
    expect(batch.byPosition[0]!['name'], 'first');
    expect(batch.byPosition[0]!['extra'], 'kept');
    expect(batch.byPosition[0]!['index'], 1);
    expect(batch.byPosition[1]!['name'], 'second');
    expect(batch.byPosition[2], isNull);
  });
}
