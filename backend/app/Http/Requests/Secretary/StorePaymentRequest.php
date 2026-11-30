<?php

namespace App\Http\Requests\Secretary;

use App\Services\PaymentMethodSettingsService;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StorePaymentRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'payment_method' => [
                'required',
                'string',
                Rule::in(app(PaymentMethodSettingsService::class)->enabledMethods()),
            ],
            'amount' => ['required', 'numeric', 'min:0.01'],
            'amount_received' => ['nullable', 'numeric', 'min:0'],
            'reference_note' => ['nullable', 'string', 'max:100'],
            'notes' => ['nullable', 'string'],
        ];
    }
}
