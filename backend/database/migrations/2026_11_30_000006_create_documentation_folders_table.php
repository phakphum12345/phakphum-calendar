<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('documentation_folders', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->string('scope', 16);
            $table->foreignId('owner_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignUuid('organization_id')->nullable()->constrained('organizations')->restrictOnDelete();
            $table->string('scope_owner_key', 64);
            $table->uuid('parent_id')->nullable();
            $table->string('parent_key', 36)->default('root');
            $table->string('name', 512);
            $table->string('name_key', 512)->nullable();
            $table->string('path', 512);
            $table->unsignedInteger('version')->default(1);
            $table->foreignId('created_by')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignId('updated_by')->nullable()->constrained('users')->restrictOnDelete();
            $table->timestamp('deleted_at')->nullable();
            $table->timestamps();
            $table->foreign('parent_id')->references('id')->on('documentation_folders')->restrictOnDelete();
            $table->index(['scope_owner_key', 'parent_key', 'name_key'], 'documentation_folder_sibling_index');
            $table->unique(['scope_owner_key', 'path'], 'documentation_folder_path_unique');
            $table->index(['scope', 'owner_user_id', 'deleted_at']);
            $table->index(['scope', 'organization_id', 'deleted_at']);
            $table->index(['scope_owner_key', 'parent_id', 'deleted_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('documentation_folders');
    }
};
