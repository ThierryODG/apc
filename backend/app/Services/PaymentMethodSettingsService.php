<?php

namespace App\Services;

use App\Models\Company;

class PaymentMethodSettingsService
{
    public function all(): array
    {
        $stored = Company::current()->payment_methods;
        $stored = is_array($stored) ? $stored : [];

        $methods = [];
        foreach (Company::defaultPaymentMethods() as $key => $default) {
            $methods[$key] = array_key_exists($key, $stored)
                ? (bool) $stored[$key]
                : $default;
        }

        return $methods;
    }

    public function enabledMethods(): array
    {
        return array_keys(array_filter($this->all()));
    }
}
