<?php

/**
 * One synthetic demo account offered by the GT CS6440 login role picker.
 *
 * @package   OpenEMR
 * @link      https://www.open-emr.org
 * @author    Tarun Chawdhury
 * @copyright Copyright (c) 2026 Tarun Chawdhury
 * @license   https://github.com/openemr/openemr/blob/master/LICENSE GNU General Public License 3
 */

declare(strict_types=1);

namespace OpenEMR\Gt;

final readonly class DemoLoginAccount
{
    /**
     * @param ?string $password null when the user must type it (e.g. admin)
     * @param ?string $email    portal accounts only: the on-record email
     */
    public function __construct(
        public string $role,
        public string $username,
        public ?string $password = null,
        public ?string $email = null,
    ) {
    }
}
