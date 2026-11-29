<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_transaction_calendar_events', function (Blueprint $table): void {
            // Null for legacy mappings; never infer a sync identity from an event ID.
            $table->string('sync_id', 128)->nullable()->after('transfer_key');
        });
    }

    public function down(): void
    {
        Schema::table('shift_transaction_calendar_events', function (Blueprint $table): void {
            $table->dropColumn('sync_id');
        });
    }
};
