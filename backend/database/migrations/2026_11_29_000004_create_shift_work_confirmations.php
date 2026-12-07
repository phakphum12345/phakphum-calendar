<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('organization_schedule_links', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('organization_id')->constrained('organizations')->cascadeOnDelete();
            $table->foreignId('schedule_owner_user_id')->constrained('users')->restrictOnDelete();
            $table->string('schedule_id', 128);
            $table->unsignedBigInteger('schedule_generation');
            $table->char('schedule_fingerprint', 64);
            $table->foreignId('linked_by_user_id')->constrained('users')->restrictOnDelete();
            $table->timestamps();
            $table->unique(['organization_id', 'schedule_id'], 'organization_schedule_link_unique');
            $table->index(['schedule_owner_user_id', 'schedule_id'], 'organization_schedule_owner_lookup');
        });

        Schema::create('shift_work_confirmations', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('organization_id')->constrained('organizations')->cascadeOnDelete();
            $table->foreignId('schedule_owner_user_id')->constrained('users')->restrictOnDelete();
            $table->string('schedule_id', 128);
            $table->unsignedBigInteger('schedule_generation');
            $table->char('schedule_fingerprint', 64);
            $table->char('assignment_id', 64);
            $table->date('roster_date');
            $table->string('employee_id', 128);
            $table->string('shift_type_id', 128);
            $table->string('shift_code', 64);
            $table->string('location', 120)->nullable();
            $table->string('status', 16)->default('pending');
            $table->foreignId('submitted_by_user_id')->constrained('users')->restrictOnDelete();
            $table->timestamp('submitted_at');
            $table->timestamp('scheduled_end_at');
            $table->foreignId('reviewed_by_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->timestamp('reviewed_at')->nullable();
            $table->text('review_reason')->nullable();
            $table->string('idempotency_key', 128);
            $table->char('request_hash', 64);
            $table->timestamps();
            $table->unique(
                ['organization_id', 'submitted_by_user_id', 'idempotency_key'],
                'shift_work_confirmation_idempotency_unique',
            );
            $table->index(['organization_id', 'status', 'roster_date'], 'shift_work_confirmation_queue');
            $table->index(
                ['organization_id', 'schedule_id', 'assignment_id', 'status'],
                'shift_work_confirmation_assignment_lookup',
            );
        });

        Schema::create('shift_work_confirmation_events', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('organization_id')->constrained('organizations')->cascadeOnDelete();
            $table->foreignUuid('confirmation_id')
                ->constrained('shift_work_confirmations')
                ->cascadeOnDelete();
            $table->foreignId('actor_user_id')->constrained('users')->restrictOnDelete();
            $table->string('event_type', 24);
            $table->string('from_status', 16)->nullable();
            $table->string('to_status', 16);
            $table->text('reason')->nullable();
            $table->json('event_data')->nullable();
            $table->timestamp('created_at');
            $table->index(['confirmation_id', 'created_at'], 'shift_work_confirmation_event_history');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('shift_work_confirmation_events');
        Schema::dropIfExists('shift_work_confirmations');
        Schema::dropIfExists('organization_schedule_links');
    }
};
