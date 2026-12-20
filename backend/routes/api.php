<?php

use App\Http\Controllers\Api\V1\CalendarSyncCoordinationController;
use App\Http\Controllers\Api\V1\ClientErrorController;
use App\Http\Controllers\Api\V1\ConfigurationDocumentController;
use App\Http\Controllers\Api\V1\DocumentationBackupController;
use App\Http\Controllers\Api\V1\DocumentationController;
use App\Http\Controllers\Api\V1\DocumentationFolderController;
use App\Http\Controllers\Api\V1\GoogleAccountController;
use App\Http\Controllers\Api\V1\HealthController;
use App\Http\Controllers\Api\V1\NotificationDeliveryController;
use App\Http\Controllers\Api\V1\NotificationPreferencesController;
use App\Http\Controllers\Api\V1\OrganizationController;
use App\Http\Controllers\Api\V1\OrganizationDepartmentController;
use App\Http\Controllers\Api\V1\RosterAnalysisController;
use App\Http\Controllers\Api\V1\ScheduleController;
use App\Http\Controllers\Api\V1\ScheduleImportJournalController;
use App\Http\Controllers\Api\V1\ShiftPayCalculationController;
use App\Http\Controllers\Api\V1\ShiftPayEmploymentProfileController;
use App\Http\Controllers\Api\V1\ShiftPayMonthlyStatementController;
use App\Http\Controllers\Api\V1\ShiftPayPersonalEstimateController;
use App\Http\Controllers\Api\V1\ShiftPayPersonalStatementController;
use App\Http\Controllers\Api\V1\ShiftPayProfileController;
use App\Http\Controllers\Api\V1\ShiftTransactionController;
use App\Http\Controllers\Api\V1\ShiftWorkConfirmationController;
use App\Http\Controllers\Api\V1\TimezoneController;
use App\Http\Controllers\Api\V1\WebPushSubscriptionController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function (): void {
    Route::get('/health', [HealthController::class, 'live'])
        ->name('api.v1.health');
    Route::get('/ready', [HealthController::class, 'ready'])
        ->name('api.v1.ready');
    Route::post('/diagnostics/client-errors', [ClientErrorController::class, 'store'])
        ->middleware('throttle:30,1')
        ->name('api.v1.diagnostics.client-errors');

    Route::middleware(['throttle:120,1', 'google.account'])->group(function (): void {
        Route::post('/roster-analysis/workbooks', [RosterAnalysisController::class, 'inspectWorkbook'])
            ->name('api.v1.roster-analysis.workbooks.inspect');
        Route::post('/roster-analysis/images', [RosterAnalysisController::class, 'inspectImage'])
            ->name('api.v1.roster-analysis.images.inspect');
        Route::get('/documentation/backup/export', [DocumentationBackupController::class, 'export'])->name('api.v1.documentation.backup.export');
        Route::post('/documentation/backup/preview', [DocumentationBackupController::class, 'preview'])->name('api.v1.documentation.backup.preview');
        Route::post('/documentation/backup/restore', [DocumentationBackupController::class, 'restore'])->name('api.v1.documentation.backup.restore');
        Route::get('/documentation/folders', [DocumentationFolderController::class, 'index'])->name('api.v1.documentation.folders.index');
        Route::get('/documentation/tree', [DocumentationFolderController::class, 'tree'])->name('api.v1.documentation.tree');
        Route::post('/documentation/folders', [DocumentationFolderController::class, 'store'])->name('api.v1.documentation.folders.store');
        Route::patch('/documentation/folders/{folderId}', [DocumentationFolderController::class, 'update'])->whereUuid('folderId')->name('api.v1.documentation.folders.update');
        Route::delete('/documentation/folders/{folderId}', [DocumentationFolderController::class, 'destroy'])->whereUuid('folderId')->name('api.v1.documentation.folders.destroy');
        Route::get('/documentation/folders/{folderId}/activity', [DocumentationFolderController::class, 'activity'])->whereUuid('folderId')->name('api.v1.documentation.folders.activity');
        Route::get('/documentation', [DocumentationController::class, 'index'])->name('api.v1.documentation.index');
        Route::post('/documentation', [DocumentationController::class, 'store'])->name('api.v1.documentation.store');
        Route::get('/documentation/{documentId}', [DocumentationController::class, 'show'])->whereUuid('documentId')->name('api.v1.documentation.show');
        Route::put('/documentation/{documentId}', [DocumentationController::class, 'update'])->whereUuid('documentId')->name('api.v1.documentation.update');
        Route::delete('/documentation/{documentId}', [DocumentationController::class, 'destroy'])->whereUuid('documentId')->name('api.v1.documentation.destroy');
        Route::get('/documentation/{documentId}/revisions', [DocumentationController::class, 'revisions'])->whereUuid('documentId')->name('api.v1.documentation.revisions');
        Route::get('/documentation/{documentId}/activity', [DocumentationController::class, 'activity'])->whereUuid('documentId')->name('api.v1.documentation.activity');
        Route::post('/documentation/{documentId}/restore', [DocumentationController::class, 'restore'])->whereUuid('documentId')->name('api.v1.documentation.restore');
        Route::get('/calendar-sync/runs', [CalendarSyncCoordinationController::class, 'index'])
            ->name('api.v1.calendar-sync.runs.index');
        Route::get('/calendar-sync/runs/{runId}', [CalendarSyncCoordinationController::class, 'show'])
            ->whereUuid('runId')->name('api.v1.calendar-sync.runs.show');
        Route::get('/calendar-sync/runs/{runId}/operations', [CalendarSyncCoordinationController::class, 'operations'])
            ->whereUuid('runId')->name('api.v1.calendar-sync.runs.operations.index');
        Route::post('/calendar-sync/leases', [CalendarSyncCoordinationController::class, 'acquire'])
            ->name('api.v1.calendar-sync.leases.acquire');
        Route::put('/calendar-sync/leases/{runId}', [CalendarSyncCoordinationController::class, 'heartbeat'])
            ->whereUuid('runId')->name('api.v1.calendar-sync.leases.heartbeat');
        Route::delete('/calendar-sync/leases/{runId}', [CalendarSyncCoordinationController::class, 'release'])
            ->whereUuid('runId')->name('api.v1.calendar-sync.leases.release');
        Route::post('/calendar-sync/leases/{runId}/operations', [CalendarSyncCoordinationController::class, 'recordOperation'])
            ->whereUuid('runId')->name('api.v1.calendar-sync.operations.store');
        Route::patch('/calendar-sync/leases/{runId}/operations/{operationKey}', [CalendarSyncCoordinationController::class, 'updateOperation'])
            ->whereUuid('runId')->where('operationKey', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.calendar-sync.operations.update');
        Route::get('/schedules/import-journals', [ScheduleImportJournalController::class, 'discover'])
            ->name('api.v1.schedules.import-journals.discover');
        Route::get('/schedules/{scheduleId}', [ScheduleController::class, 'show'])
            ->where('scheduleId', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.schedules.show');
        Route::put('/schedules/{scheduleId}', [ScheduleController::class, 'store'])
            ->where('scheduleId', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.schedules.store');
        Route::delete('/schedules/{scheduleId}', [ScheduleController::class, 'destroy'])
            ->where('scheduleId', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.schedules.destroy');
        Route::get('/schedules/{scheduleId}/import-journals', [ScheduleImportJournalController::class, 'index'])
            ->where('scheduleId', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.schedules.import-journals.index');
        Route::post('/schedules/{scheduleId}/import-journals', [ScheduleImportJournalController::class, 'store'])
            ->where('scheduleId', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.schedules.import-journals.store');
        Route::get('/me', [GoogleAccountController::class, 'show'])
            ->name('api.v1.me');
        Route::get('/me/timezone', [TimezoneController::class, 'showPersonal'])
            ->name('api.v1.me.timezone.show');
        Route::put('/me/timezone', [TimezoneController::class, 'updatePersonal'])
            ->name('api.v1.me.timezone.update');
        Route::get('/configuration/{configKey}', [ConfigurationDocumentController::class, 'showPersonal'])
            ->where('configKey', '[A-Za-z0-9._:-]{1,160}')
            ->name('api.v1.configuration.personal.show');
        Route::put('/configuration/{configKey}', [ConfigurationDocumentController::class, 'updatePersonal'])
            ->where('configKey', '[A-Za-z0-9._:-]{1,160}')
            ->name('api.v1.configuration.personal.update');
        Route::get('/configuration/{configKey}/revisions', [ConfigurationDocumentController::class, 'personalRevisions'])
            ->where('configKey', '[A-Za-z0-9._:-]{1,160}')
            ->name('api.v1.configuration.personal.revisions');
        Route::get('/organizations/{organizationId}/configuration/{configKey}', [ConfigurationDocumentController::class, 'showOrganization'])
            ->whereUuid('organizationId')->where('configKey', '[A-Za-z0-9._:-]{1,160}')
            ->name('api.v1.organizations.configuration.show');
        Route::put('/organizations/{organizationId}/configuration/{configKey}', [ConfigurationDocumentController::class, 'updateOrganization'])
            ->whereUuid('organizationId')->where('configKey', '[A-Za-z0-9._:-]{1,160}')
            ->name('api.v1.organizations.configuration.update');
        Route::get('/organizations/{organizationId}/configuration/{configKey}/revisions', [ConfigurationDocumentController::class, 'organizationRevisions'])
            ->whereUuid('organizationId')->where('configKey', '[A-Za-z0-9._:-]{1,160}')
            ->name('api.v1.organizations.configuration.revisions');
        Route::get('/organizations/{organizationId}/roster-timezone', [TimezoneController::class, 'showOrganizationRoster'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.roster-timezone.show');
        Route::put('/organizations/{organizationId}/roster-timezone', [TimezoneController::class, 'updateOrganizationRoster'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.roster-timezone.update');
        Route::get('/shift-pay/personal-statements', [ShiftPayPersonalStatementController::class, 'index'])
            ->name('api.v1.shift-pay.personal-statements.index');
        Route::post('/shift-pay/personal-statements', [ShiftPayPersonalStatementController::class, 'store'])
            ->name('api.v1.shift-pay.personal-statements.store');
        Route::get('/shift-pay/personal-statements/{statementId}', [ShiftPayPersonalStatementController::class, 'show'])
            ->whereUuid('statementId')->name('api.v1.shift-pay.personal-statements.show');
        Route::post('/shift-pay/personal-statements/{statementId}/corrections', [ShiftPayPersonalStatementController::class, 'correct'])
            ->whereUuid('statementId')->name('api.v1.shift-pay.personal-statements.corrections.store');
        Route::get('/shift-pay/personal-estimates', [ShiftPayPersonalEstimateController::class, 'index'])
            ->name('api.v1.shift-pay.personal-estimates.index');
        Route::post('/shift-pay/personal-estimates', [ShiftPayPersonalEstimateController::class, 'store'])
            ->name('api.v1.shift-pay.personal-estimates.store');
        Route::get('/shift-pay/employment-profiles', [ShiftPayEmploymentProfileController::class, 'index'])
            ->name('api.v1.shift-pay.employment-profiles.index');
        Route::post('/shift-pay/employment-profiles', [ShiftPayEmploymentProfileController::class, 'store'])
            ->name('api.v1.shift-pay.employment-profiles.store');
        Route::get('/shift-pay/employment-profiles/effective', [ShiftPayEmploymentProfileController::class, 'effective'])
            ->name('api.v1.shift-pay.employment-profiles.effective');
        Route::get('/shift-pay/employment-profiles/{profileId}', [ShiftPayEmploymentProfileController::class, 'show'])
            ->whereUuid('profileId')->name('api.v1.shift-pay.employment-profiles.show');
        Route::post('/shift-pay/calculations', [ShiftPayCalculationController::class, 'store'])
            ->name('api.v1.shift-pay.calculations.store');
        Route::get('/shift-pay/snapshots', [ShiftPayCalculationController::class, 'index'])
            ->name('api.v1.shift-pay.snapshots.index');
        Route::get('/shift-pay/snapshots/{snapshotId}/corrections', [ShiftPayCalculationController::class, 'corrections'])
            ->whereUuid('snapshotId')
            ->name('api.v1.shift-pay.snapshots.corrections');
        Route::post('/shift-pay/snapshots/{snapshotId}/corrections', [ShiftPayCalculationController::class, 'createCorrection'])
            ->whereUuid('snapshotId')
            ->name('api.v1.shift-pay.snapshots.corrections.store');
        Route::get('/shift-pay/snapshots/{snapshotId}', [ShiftPayCalculationController::class, 'show'])
            ->whereUuid('snapshotId')
            ->name('api.v1.shift-pay.snapshots.show');
        Route::get('/shift-pay/profile', [ShiftPayProfileController::class, 'show'])
            ->name('api.v1.shift-pay.profile.show');
        Route::put('/shift-pay/profile', [ShiftPayProfileController::class, 'update'])
            ->name('api.v1.shift-pay.profile.update');
        Route::get('/organizations/{organizationId}/shift-pay-rules', [ShiftPayProfileController::class, 'organizationRules'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.shift-pay-rules.show');
        Route::put('/organizations/{organizationId}/shift-pay-rules', [ShiftPayProfileController::class, 'updateOrganizationRules'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.shift-pay-rules.update');
        Route::put('/organizations/{organizationId}/schedules/{scheduleId}/link', [ShiftWorkConfirmationController::class, 'linkSchedule'])
            ->whereUuid('organizationId')->where('scheduleId', '[A-Za-z0-9._:-]{1,128}')
            ->name('api.v1.organizations.schedules.link');
        Route::get('/organizations/{organizationId}/work-confirmations', [ShiftWorkConfirmationController::class, 'index'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.work-confirmations.index');
        Route::post('/organizations/{organizationId}/work-confirmations', [ShiftWorkConfirmationController::class, 'store'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.work-confirmations.store');
        Route::post('/organizations/{organizationId}/work-confirmations/{confirmationId}/approve', [ShiftWorkConfirmationController::class, 'approve'])
            ->whereUuid('organizationId')->whereUuid('confirmationId')
            ->name('api.v1.organizations.work-confirmations.approve');
        Route::post('/organizations/{organizationId}/work-confirmations/{confirmationId}/reject', [ShiftWorkConfirmationController::class, 'reject'])
            ->whereUuid('organizationId')->whereUuid('confirmationId')
            ->name('api.v1.organizations.work-confirmations.reject');
        Route::get('/organizations/{organizationId}/shift-pay/my-statements', [ShiftPayMonthlyStatementController::class, 'mine'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.shift-pay.my-statements');
        Route::get('/organizations/{organizationId}/shift-pay/statements', [ShiftPayMonthlyStatementController::class, 'index'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.shift-pay.statements.index');
        Route::post('/organizations/{organizationId}/shift-pay/statements', [ShiftPayMonthlyStatementController::class, 'store'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.shift-pay.statements.store');
        Route::get('/organizations/{organizationId}/shift-pay/statements/{statementId}', [ShiftPayMonthlyStatementController::class, 'show'])
            ->whereUuid('organizationId')->whereUuid('statementId')
            ->name('api.v1.organizations.shift-pay.statements.show');
        Route::post('/organizations/{organizationId}/shift-pay/statements/{statementId}/corrections', [ShiftPayMonthlyStatementController::class, 'correct'])
            ->whereUuid('organizationId')->whereUuid('statementId')
            ->name('api.v1.organizations.shift-pay.statements.correct');
        Route::get('/organizations', [OrganizationController::class, 'index'])
            ->name('api.v1.organizations.index');
        Route::post('/organizations', [OrganizationController::class, 'store'])
            ->name('api.v1.organizations.store');
        Route::get('/organization-join-requests', [OrganizationController::class, 'myJoinRequests'])
            ->name('api.v1.organization-join-requests.index');
        Route::post('/organization-join-requests', [OrganizationController::class, 'requestMembership'])
            ->name('api.v1.organization-join-requests.store');
        Route::get('/organizations/{organizationId}/members', [OrganizationController::class, 'members'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.members');
        Route::get('/organizations/{organizationId}/departments', [OrganizationDepartmentController::class, 'index'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.departments.index');
        Route::post('/organizations/{organizationId}/departments', [OrganizationDepartmentController::class, 'store'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.departments.store');
        Route::patch('/organizations/{organizationId}/departments/{departmentId}', [OrganizationDepartmentController::class, 'update'])
            ->whereUuid('organizationId')->whereUuid('departmentId')
            ->name('api.v1.organizations.departments.update');
        Route::get('/organizations/{organizationId}/membership-audit', [OrganizationController::class, 'membershipAudit'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.membership-audit');
        Route::get('/notifications/preferences', [NotificationPreferencesController::class, 'index'])
            ->name('api.v1.notifications.preferences.index');
        Route::put('/notifications/preferences', [NotificationPreferencesController::class, 'update'])
            ->name('api.v1.notifications.preferences.update');
        Route::get('/notifications/deliveries', [NotificationDeliveryController::class, 'index'])
            ->name('api.v1.notifications.deliveries.index');
        Route::post('/push-subscriptions', [WebPushSubscriptionController::class, 'store'])
            ->name('api.v1.push-subscriptions.store');
        Route::delete('/push-subscriptions', [WebPushSubscriptionController::class, 'destroy'])
            ->name('api.v1.push-subscriptions.destroy');
        Route::post('/organizations/{organizationId}/members', [OrganizationController::class, 'addMember'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.members.store');
        Route::put('/organizations/{organizationId}/members/{userId}/department', [OrganizationDepartmentController::class, 'updateMemberDepartment'])
            ->whereUuid('organizationId')->whereNumber('userId')
            ->name('api.v1.organizations.members.department.update');
        Route::patch('/organizations/{organizationId}/members/{userId}', [OrganizationController::class, 'updateMemberRole'])
            ->whereUuid('organizationId')
            ->whereNumber('userId')
            ->name('api.v1.organizations.members.update');
        Route::delete('/organizations/{organizationId}/members/{userId}', [OrganizationController::class, 'removeMember'])
            ->whereUuid('organizationId')
            ->whereNumber('userId')
            ->name('api.v1.organizations.members.destroy');
        Route::get('/organizations/{organizationId}/join-requests', [OrganizationController::class, 'joinRequests'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.join-requests.index');
        Route::post('/organizations/{organizationId}/join-requests/{requestId}/approve', [OrganizationController::class, 'approveJoinRequest'])
            ->whereUuid('organizationId')
            ->whereNumber('requestId')
            ->name('api.v1.organizations.join-requests.approve');
        Route::post('/organizations/{organizationId}/join-requests/{requestId}/reject', [OrganizationController::class, 'rejectJoinRequest'])
            ->whereUuid('organizationId')
            ->whereNumber('requestId')
            ->name('api.v1.organizations.join-requests.reject');
        Route::get('/organizations/{organizationId}/shift-policies', [OrganizationController::class, 'policies'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.policies');
        Route::put('/organizations/{organizationId}/shift-policies/{workflowType}', [OrganizationController::class, 'updatePolicy'])
            ->whereUuid('organizationId')
            ->name('api.v1.organizations.policies.update');

        Route::get('/shift-transactions', [ShiftTransactionController::class, 'index'])
            ->name('api.v1.shift-transactions.index');
        Route::post('/shift-transactions', [ShiftTransactionController::class, 'store'])
            ->name('api.v1.shift-transactions.store');
        Route::get('/shift-transactions/{transactionId}', [ShiftTransactionController::class, 'show'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.show');
        Route::post('/shift-transactions/{transactionId}/confirm', [ShiftTransactionController::class, 'confirm'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.confirm');
        Route::post('/shift-transactions/{transactionId}/reject', [ShiftTransactionController::class, 'reject'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.reject');
        Route::post('/shift-transactions/{transactionId}/approve', [ShiftTransactionController::class, 'approve'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.approve');
        Route::post('/shift-transactions/{transactionId}/reject-by-approver', [ShiftTransactionController::class, 'rejectByApprover'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.reject-by-approver');
        Route::post('/shift-transactions/{transactionId}/cancel', [ShiftTransactionController::class, 'cancel'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.cancel');
        Route::post('/shift-transactions/{transactionId}/calendar-sync/start', [ShiftTransactionController::class, 'startSync'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.calendar-sync.start');
        Route::post('/shift-transactions/{transactionId}/calendar-sync/complete', [ShiftTransactionController::class, 'completeSync'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.calendar-sync.complete');
        Route::post('/shift-transactions/{transactionId}/calendar-sync/verify', [ShiftTransactionController::class, 'verifyCalendarEvents'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.calendar-sync.verify');
        Route::post('/shift-transactions/{transactionId}/calendar-sync/fail', [ShiftTransactionController::class, 'failSync'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.calendar-sync.fail');
        Route::post('/shift-transactions/{transactionId}/fulfill', [ShiftTransactionController::class, 'fulfill'])
            ->whereUuid('transactionId')->name('api.v1.shift-transactions.fulfill');
    });
});
