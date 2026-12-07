<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('documentation_backup_restore_runs', function (Blueprint $table): void {
            $table->bigIncrements('id');
            $table->string('scope_owner_key', 64);
            $table->foreignId('actor_user_id')->constrained('users')->restrictOnDelete();
            $table->string('idempotency_key', 128);
            $table->char('payload_sha256', 64);
            $table->json('imported_counts');
            $table->timestamp('created_at')->useCurrent();
            $table->unique(['scope_owner_key', 'idempotency_key'], 'documentation_backup_restore_idempotency_unique');
            $table->index(['scope_owner_key', 'id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('documentation_backup_restore_runs');
    }
};
