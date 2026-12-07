<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('notification_outbox', function (Blueprint $table): void {
            $table->string('request_id', 128)->nullable()->index();
        });
    }

    public function down(): void
    {
        Schema::table('notification_outbox', function (Blueprint $table): void {
            $table->dropIndex('notification_outbox_request_id_index');
            $table->dropColumn('request_id');
        });
    }
};
