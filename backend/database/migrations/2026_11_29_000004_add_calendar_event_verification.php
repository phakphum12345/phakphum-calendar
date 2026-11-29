<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_transaction_calendar_events', function (Blueprint $table): void {
            $table->string('verification_status', 24)->default('unverified');
            $table->string('verified_google_subject', 255)->nullable();
            $table->string('verified_etag', 512)->nullable();
            $table->char('verification_fingerprint', 64)->nullable();
            $table->timestamp('verified_at')->nullable();
            $table->index(['transaction_id', 'verification_status'], 'shift_tx_calendar_verification_lookup');
        });
    }

    public function down(): void
    {
        Schema::table('shift_transaction_calendar_events', function (Blueprint $table): void {
            $table->dropIndex('shift_tx_calendar_verification_lookup');
            $table->dropColumn([
                'verification_status',
                'verified_google_subject',
                'verified_etag',
                'verification_fingerprint',
                'verified_at',
            ]);
        });
    }
};
