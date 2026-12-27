<?php

/**
 * Where the GT CS6440 demo login picker runs, which decides what it offers.
 *
 * @package   OpenEMR
 * @link      https://www.open-emr.org
 * @author    Tarun Chawdhury
 * @copyright Copyright (c) 2026 Tarun Chawdhury
 * @license   https://github.com/openemr/openemr/blob/master/LICENSE GNU General Public License 3
 */

declare(strict_types=1);

namespace OpenEMR\Gt;

enum DemoLoginPickerMode
{
    /** No picker: login pages render as upstream. */
    case Off;
    /** A student's own machine: all demo accounts, including admin. */
    case Local;
    /** The shared GT server: demo accounts without admin. */
    case Hosted;

    public static function fromSetting(string $value): self
    {
        return match (strtolower(trim($value))) {
            '1', 'local' => self::Local,
            'hosted' => self::Hosted,
            default => self::Off,
        };
    }
}
