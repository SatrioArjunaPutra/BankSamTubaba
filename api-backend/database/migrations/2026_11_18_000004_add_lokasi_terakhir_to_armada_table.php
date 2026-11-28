<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Posisi terakhir bentor selama menuju penjemputan. Hanya satu titik
     * (tanpa riwayat jejak) dan dikosongkan saat sampah diambil.
     */
    public function up(): void
    {
        Schema::table('armada', function (Blueprint $table) {
            $table->decimal('lat_terakhir', 10, 7)->nullable()->after('status');
            $table->decimal('lng_terakhir', 10, 7)->nullable()->after('lat_terakhir');
            $table->timestamp('lokasi_at')->nullable()->after('lng_terakhir');
        });
    }

    public function down(): void
    {
        Schema::table('armada', function (Blueprint $table) {
            $table->dropColumn(['lat_terakhir', 'lng_terakhir', 'lokasi_at']);
        });
    }
};
