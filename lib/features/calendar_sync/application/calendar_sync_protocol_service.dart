import '../../diff_engine/domain/calendar_event_candidate.dart';
import '../domain/calendar_sync_execution_result.dart';
import '../domain/calendar_sync_protocol.dart';
import 'calendar_sync_executor.dart';
import 'calendar_sync_service.dart';

/// Executes a validated command list through the existing repository boundary.
///
/// The protocol request is already a plan. Re-planning a partial command list
/// as if it were the complete desired calendar state could delete unrelated
/// managed events. Keep execution bounded to the exact commands in the request.
class CalendarSyncProtocolService implements CalendarSyncProtocol {
  CalendarSyncProtocolService({
    required CalendarSyncService service,
  }) : _executor = CalendarSyncExecutor(repository: service.repository);

  final CalendarSyncExecutor _executor;

  @override
  Future<CalendarSyncProtocolResult> synchronize(
    CalendarSyncProtocolRequest request,
  ) async {
    request.validate();

    try {
      final results = await _executor.execute(
        commands: request.commands,
        dryRun: request.dryRun,
        continueOnError: request.continueOnError,
      );

      return _toProtocolResult(
        request: request,
        results: results,
      );
    } on Object catch (error) {
      return CalendarSyncProtocolResult(
        syncId: request.syncId,
        status: CalendarSyncProtocolStatus.failed,
        commandsPlanned: request.commands.length,
        commandsExecuted: 0,
        commandsSkipped: request.commands.length,
        errors: <CalendarSyncProtocolError>[
          CalendarSyncProtocolError(
            code: 'SYNC_EXECUTION_ERROR',
            message: error.toString(),
          ),
        ],
      );
    }
  }

  CalendarSyncProtocolResult _toProtocolResult({
    required CalendarSyncProtocolRequest request,
    required List<CalendarSyncExecutionResult> results,
  }) {
    final errors = results
        .where((result) => !result.succeeded)
        .map(
          (result) => CalendarSyncProtocolError(
            code: 'SYNC_COMMAND_FAILED',
            message: result.error?.toString() ??
                'Calendar synchronization command failed.',
            command: result.command,
          ),
        )
        .toList(growable: false);
    final commandsExecuted = results.where((result) => result.applied).length;

    return CalendarSyncProtocolResult(
      syncId: request.syncId,
      status: _status(
        request: request,
        results: results,
        errors: errors,
      ),
      commandsPlanned: request.commands.length,
      commandsExecuted: commandsExecuted,
      // Include explicit skips, dry-run commands, failures and commands not
      // attempted after fail-fast in the total skipped/not-applied count.
      commandsSkipped: request.commands.length - commandsExecuted,
      errors: errors,
    );
  }

  CalendarSyncProtocolStatus _status({
    required CalendarSyncProtocolRequest request,
    required List<CalendarSyncExecutionResult> results,
    required List<CalendarSyncProtocolError> errors,
  }) {
    if (request.dryRun) {
      return CalendarSyncProtocolStatus.dryRun;
    }

    if (errors.isEmpty) {
      return CalendarSyncProtocolStatus.completed;
    }

    if (results.isNotEmpty) {
      return CalendarSyncProtocolStatus.completedWithErrors;
    }

    return CalendarSyncProtocolStatus.failed;
  }
}
