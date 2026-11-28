<?php

namespace App\Http\Requests\Bs;

use App\Http\Requests\RegisterRequest;
use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;

/**
 * Pengelola hanya mengubah informasi layanan. Nama, kode, wilayah, dan
 * titik koordinat bank sampah tetap dikelola DLH.
 */
class UbahProfilBankRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, ValidationRule|array<mixed>|string>
     */
    public function rules(): array
    {
        return [
            'no_hp_publik' => ['sometimes', 'nullable', 'string', 'regex:'.RegisterRequest::POLA_HP],
            'jam_buka' => ['sometimes', 'nullable', 'string', 'max:120'],
            'alamat' => ['sometimes', 'nullable', 'string', 'max:255'],
        ];
    }

    /**
     * @return array<string, string>
     */
    public function messages(): array
    {
        return ['no_hp_publik.regex' => 'Nomor HP diawali 08, 628, atau +628.'];
    }

    /**
     * @return array<string, string>
     */
    public function attributes(): array
    {
        return ['no_hp_publik' => 'nomor HP publik', 'jam_buka' => 'jam buka', 'alamat' => 'alamat'];
    }
}
