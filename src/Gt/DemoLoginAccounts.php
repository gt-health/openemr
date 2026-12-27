<?php

/**
 * Role picker accounts for the GT CS6440 lab environment.
 *
 * These are the synthetic users from the standard OpenEMR demo data
 * (demo_5_0_0_5.sql), as listed in the course lab handout. The picker is
 * controlled by the OPENEMR_DEMO_LOGIN_PICKER environment variable (see
 * docker/gt-local/compose.yaml):
 *
 *   local  (or 1) every demo account, including admin (password never filled)
 *   hosted        every demo account except admin (shared GT server)
 *   anything else no picker; both login pages render exactly as upstream
 *
 * Labels use first names only so the page does not give away lab answers.
 *
 * @package   OpenEMR
 * @link      https://www.open-emr.org
 * @author    Tarun Chawdhury
 * @copyright Copyright (c) 2026 Tarun Chawdhury
 * @license   https://github.com/openemr/openemr/blob/master/LICENSE GNU General Public License 3
 */

declare(strict_types=1);

namespace OpenEMR\Gt;

final readonly class DemoLoginAccounts
{
    public const ENV_FLAG = 'OPENEMR_DEMO_LOGIN_PICKER';

    public function __construct(private DemoLoginPickerMode $mode)
    {
    }

    public static function fromEnvironment(): self
    {
        $value = getenv(self::ENV_FLAG);
        return new self(DemoLoginPickerMode::fromSetting(is_string($value) ? $value : ''));
    }

    public function isEnabled(): bool
    {
        return $this->mode !== DemoLoginPickerMode::Off;
    }

    /**
     * Provider login accounts. Admin's password is never pre-filled, and admin
     * is left out entirely in hosted mode.
     *
     * @return list<DemoLoginAccount>
     */
    public function providerAccounts(): array
    {
        $staff = [
            new DemoLoginAccount('Physician', 'physician', 'physician'),
            new DemoLoginAccount('Clinician', 'clinician', 'clinician'),
            new DemoLoginAccount('Accountant', 'accountant', 'accountant'),
            new DemoLoginAccount('Front desk receptionist', 'receptionist', 'receptionist'),
        ];
        return match ($this->mode) {
            DemoLoginPickerMode::Off => [],
            DemoLoginPickerMode::Hosted => $staff,
            DemoLoginPickerMode::Local => [new DemoLoginAccount('Administrator', 'admin'), ...$staff],
        };
    }

    /**
     * Patient portal accounts.
     *
     * @return list<DemoLoginAccount>
     */
    public function portalAccounts(): array
    {
        if (!$this->isEnabled()) {
            return [];
        }
        return [
            new DemoLoginAccount('Phil', 'Phil1', 'phil', 'heya@invalid.email.com'),
            new DemoLoginAccount('Susan', 'Susan2', 'susan', 'nana@invalid.email.com'),
        ];
    }
}
