<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('documentation_documents', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->string('scope', 16);
            $table->foreignId('owner_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignUuid('organization_id')->nullable()->constrained('organizations')->restrictOnDelete();
            $table->string('scope_owner_key', 64);
            $table->string('folder_path', 512)->default('');
            $table->string('title', 200);
            $table->string('filename', 160);
            $table->string('filename_key', 160)->nullable();
            $table->uuid('current_revision_id')->nullable();
            $table->unsignedInteger('current_revision_number')->default(0);
            $table->timestamp('deleted_at')->nullable();
            $table->timestamps();
            $table->unique(['scope_owner_key', 'folder_path', 'filename_key'], 'documentation_document_location_unique');
            $table->index(['scope', 'owner_user_id', 'deleted_at']);
            $table->index(['scope', 'organization_id', 'deleted_at']);
        });
        Schema::create('documentation_revisions', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->uuid('document_id');
            $table->unsignedInteger('revision_number');
            $table->char('content_sha256', 64);
            $table->longText('encrypted_content');
            $table->foreignId('author_user_id')->constrained('users')->restrictOnDelete();
            $table->string('change_note', 500)->nullable();
            $table->string('idempotency_key', 128)->nullable();
            $table->timestamps();
            $table->foreign('document_id')->references('id')->on('documentation_documents')->cascadeOnDelete();
            $table->unique(['document_id', 'revision_number'], 'documentation_revision_number_unique');
            $table->unique(['document_id', 'idempotency_key'], 'documentation_revision_idempotency_unique');
            $table->index(['document_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('documentation_revisions');
        Schema::dropIfExists('documentation_documents');
    }
};
