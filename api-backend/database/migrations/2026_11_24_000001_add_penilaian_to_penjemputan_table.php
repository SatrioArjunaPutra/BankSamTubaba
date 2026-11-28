<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Penilaian warga untuk penjemputan yang selesai (bintang 1–5 dan ulasan
     * singkat), dipakai DLH untuk menilai mutu layanan tiap bank sampah.
     */
    public function up(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->unsignedTinyInteger('rating')->nullable()->after('kendala_at');
            $table->string('ulasan', 255)->nullable()->after('rating');
            $table->timestamp('dinilai_at')->nullable()->after('ulasan');
        });
    }

    public function down(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->dropColumn(['rating', 'ulasan', 'dinilai_at']);
        });
    }
};
