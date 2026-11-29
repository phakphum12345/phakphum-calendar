<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_transaction_calendar_events', function (Blueprint $table): void {
            $table->char('verified_schedule_fingerprint', 64)->nullable()->after('verification_fingerprint');
        });
    }

    public function down(): void
    {
        Schema::table('shift_transaction_calendar_events', function (Blueprint $table): void {
            $table->dropColumn('verified_schedule_fingerprint');
        });
    }
};
