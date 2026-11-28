<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Waktu bentor menerima tugas yang ditugaskan bank sampah, seperti order
     * yang diterima driver. Kosong lagi bila tugas dialihkan ke bentor lain.
     */
    public function up(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->timestamp('diterima_at')->nullable()->after('dijadwalkan_at');
        });
    }

    public function down(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->dropColumn('diterima_at');
        });
    }
};
