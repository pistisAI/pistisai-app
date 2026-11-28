// Names match the connector gateway wire contract. The analyzer's
// lowerCamelCase preference would hide that match.
// ignore_for_file: constant_identifier_names

/// Paths, statuses, and error table from the connector wire contract.
///
/// Availability fails closed. The gateway remains authoritative for
/// entitlement and route availability. [OPERATION_DEADLINE_SECONDS] is not a
/// config key: a connect link lives 600 seconds, so a slow authorization
/// settles active, not failed.
library;

/// `v1/connectors` and the routes under it.
abstract final class ConnectorWirePaths {
  static const String CONNECTORS_PATH = 'v1/connectors';
  static const String CONNECTOR_SEARCH_PATH = '$CONNECTORS_PATH/search';
  static const String CONNECTOR_SCHEMAS_PATH = '$CONNECTORS_PATH/schemas';
  static const String CONNECTOR_EXECUTE_PATH = '$CONNECTORS_PATH/execute';
  static const String CONNECTOR_CONNECTIONS_PATH =
      '$CONNECTORS_PATH/connections';
  static const String CONNECTOR_ACCOUNTS_PATH = '$CONNECTORS_PATH/accounts';
  static const String CONNECTOR_FILE_UPLOAD_PATH =
      '$CONNECTORS_PATH/files/upload';
  static const int CONNECTOR_FILE_MAX_BYTES = 20 * 1024 * 1024;
}

/// Fixed connect-link lifetime. Not read from configuration.
const double OPERATION_DEADLINE_SECONDS = 600.0;

double operationDeadlineSeconds(Object? config) => OPERATION_DEADLINE_SECONDS;

/// Six account states. Vendor `INITIALIZING` and `INITIATED` both arrive as
/// [ConnectionStatus.pending]. Any other value is a contract break.
enum ConnectionStatus { pending, active, failed, expired, revoked, inactive }

class ConnectionStatusParse {
  final ConnectionStatus? status;
  final String? raw;
  final bool contractBreak;

  const ConnectionStatusParse.known(this.status, this.raw)
      : contractBreak = false;

  const ConnectionStatusParse.broken(this.raw)
      : status = null,
        contractBreak = true;
}

const String vendorStatusInitializing = 'INITIALIZING';
const String vendorStatusInitiated = 'INITIATED';

ConnectionStatusParse parseConnectionStatus(String? raw) {
  switch (raw) {
    case 'pending':
    case vendorStatusInitializing:
    case vendorStatusInitiated:
      return ConnectionStatusParse.known(ConnectionStatus.pending, raw);
    case 'active':
      return ConnectionStatusParse.known(ConnectionStatus.active, raw);
    case 'failed':
      return ConnectionStatusParse.known(ConnectionStatus.failed, raw);
    case 'expired':
      return ConnectionStatusParse.known(ConnectionStatus.expired, raw);
    case 'revoked':
      return ConnectionStatusParse.known(ConnectionStatus.revoked, raw);
    case 'inactive':
      return ConnectionStatusParse.known(ConnectionStatus.inactive, raw);
    default:
      return ConnectionStatusParse.broken(raw);
  }
}

enum ConnectorReturnTarget {
  hermesDesktop('hermes-desktop'),
  hermesDesktopDev('hermes-desktop-dev'),
  portal('portal');

  final String wireValue;
  const ConnectorReturnTarget(this.wireValue);

  static ConnectorReturnTarget? parse(String? raw) {
    for (final value in ConnectorReturnTarget.values) {
      if (value.wireValue == raw) return value;
    }
    return null;
  }
}

enum ConnectorInitiator {
  agentTool('agent_tool'),
  desktopPage('desktop_page'),
  cardRetry('card_retry');

  final String wireValue;
  const ConnectorInitiator(this.wireValue);

  static ConnectorInitiator? parse(String? raw) {
    for (final value in ConnectorInitiator.values) {
      if (value.wireValue == raw) return value;
    }
    return null;
  }
}

enum ErrorFamily { product, backend }

class SingleCallExecuteFailure {
  final ErrorFamily family;
  final int httpStatus;

  const SingleCallExecuteFailure(this.family, this.httpStatus);
}

/// Single-call execute failures. Unknown codes are not in this map; callers
/// still render the raw code.
const Map<String, SingleCallExecuteFailure> singleCallExecuteFailures =
    <String, SingleCallExecuteFailure>{
  'TOOL_NOT_ALLOWED': SingleCallExecuteFailure(ErrorFamily.product, 403),
  'CONNECTION_REQUIRED': SingleCallExecuteFailure(ErrorFamily.product, 409),
  'CONNECTION_EXPIRED': SingleCallExecuteFailure(ErrorFamily.product, 409),
  'ALIAS_REQUIRED': SingleCallExecuteFailure(ErrorFamily.product, 422),
  'ALIAS_UNKNOWN': SingleCallExecuteFailure(ErrorFamily.product, 422),
  'INVALID_ARGUMENTS': SingleCallExecuteFailure(ErrorFamily.product, 422),
  'TOOL_NOT_FOUND': SingleCallExecuteFailure(ErrorFamily.product, 404),
  'PROVIDER_ERROR': SingleCallExecuteFailure(ErrorFamily.backend, 502),
  'PROVIDER_RATE_LIMITED': SingleCallExecuteFailure(ErrorFamily.backend, 429),
};

/// Legacy array envelope carries only these codes, always under HTTP 200.
const Set<String> legacyArrayEnvelopeCodes = <String>{
  'TOOL_NOT_ALLOWED',
  'CONNECTION_REQUIRED',
  'TOOL_NOT_FOUND',
  'PROVIDER_ERROR',
};

const int legacyArrayEnvelopeHttpStatus = 200;

/// Unknown codes from a newer gateway still render as themselves.
String renderConnectorErrorCode(String code) => code;

int? singleCallHttpStatus(String code) =>
    singleCallExecuteFailures[code]?.httpStatus;

ErrorFamily? singleCallErrorFamily(String code) =>
    singleCallExecuteFailures[code]?.family;

int? httpStatusForConnectorError(
  String code, {
  required bool legacyArrayEnvelope,
}) {
  if (legacyArrayEnvelope) return legacyArrayEnvelopeHttpStatus;
  return singleCallExecuteFailures[code]?.httpStatus;
}

/// Malformed availability config fails closed. Added fields are ignored.
/// A bare bool, or a map whose `available` value is a bool, is the gate.
/// The gateway remains authoritative; this never reads a deadline.
bool connectorAvailabilityOpen(Object? config) {
  if (config is bool) return config;
  if (config is Map) {
    final gate = config['available'];
    if (gate is bool) return gate;
  }
  return false;
}

/// Execute results lined up by list position. A wire `index` field is kept
/// as an ordinary field and is never used to reorder. A payload that is not
/// a list fails closed.
class CorrelatedConnectorResults {
  final List<Map<String, Object?>?> byPosition;
  final bool failedClosed;

  const CorrelatedConnectorResults({
    required this.byPosition,
    required this.failedClosed,
  });

  static CorrelatedConnectorResults parse(Object? payload) {
    if (payload is! List) {
      return const CorrelatedConnectorResults(
        byPosition: [],
        failedClosed: true,
      );
    }
    final slots = <Map<String, Object?>?>[];
    for (final item in payload) {
      if (item is Map) {
        slots.add(<String, Object?>{
          for (final entry in item.entries) entry.key.toString(): entry.value,
        });
      } else {
        slots.add(null);
      }
    }
    return CorrelatedConnectorResults(
      byPosition: slots,
      failedClosed: false,
    );
  }
}
