<?php

namespace App\Http\Requests\Bentor;

use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;

/**
 * Dipakai untuk status tugas (menuju|diambil) dan status armada
 * (siaga|nonaktif); pilihan yang sah ditentukan oleh route.
 */
class UbahStatusRequest extends FormRequest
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
        $pilihan = $this->routeIs('bentor.armada.status') ? 'siaga,nonaktif' : 'menuju,diambil';

        $aturan = ['status' => ['required', 'in:'.$pilihan]];

        if (! $this->routeIs('bentor.armada.status')) {
            // Foto bukti hanya untuk status diambil; dikirim lewat POST + _method=PATCH
            $aturan['foto_bukti'] = ['nullable', 'prohibited_unless:status,diambil', 'file', 'mimes:jpg,jpeg,png,webp', 'max:2048'];
        }

        return $aturan;
    }
}
