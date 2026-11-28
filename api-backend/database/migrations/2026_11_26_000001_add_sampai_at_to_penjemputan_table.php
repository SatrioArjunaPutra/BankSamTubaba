<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Waktu bentor sampai di lokasi warga, seperti "driver sudah tiba". Warga
     * dikabari dan timer tunggu bentor tetap berjalan walau aplikasi ditutup.
     * Kosong lagi bila bentor melapor kendala.
     */
    public function up(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->timestamp('sampai_at')->nullable()->after('diterima_at');
        });
    }

    public function down(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->dropColumn('sampai_at');
        });
    }
};
