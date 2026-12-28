/**
 * GT CS6440 lab: demo account dropdown and academic-use notice for the
 * provider login and patient portal login pages.
 *
 * OpenEMR's own files are not modified. Apache adds this script to the two
 * login pages (see gt-lab.conf) unless OPENEMR_DEMO_LOGIN_PICKER=0, and it
 * reads the accounts for this deployment from /gt-lab/demo-accounts.json
 * (accounts-local.json or accounts-hosted.json).
 *
 * Copyright (c) 2026 Tarun Chawdhury
 * License: GNU General Public License 3 (https://github.com/openemr/openemr/blob/master/LICENSE)
 */
(function () {
    'use strict';

    var NOTICE_TITLE = 'Sandbox for academic use only.';
    var NOTICE_TEXT = ' Not intended for production or commercial use. All data here is synthetic; '
        + 'do not use or enter any PII, PHI or PCI (payment card) data.';

    function el(tag, attrs, text) {
        var node = document.createElement(tag);
        Object.keys(attrs || {}).forEach(function (key) {
            node.setAttribute(key, attrs[key]);
        });
        if (text) {
            node.textContent = text;
        }
        return node;
    }

    function notice() {
        var box = el('div', { id: 'gt-academic-disclaimer', 'class': 'alert alert-warning small', role: 'note' });
        box.appendChild(el('strong', {}, NOTICE_TITLE));
        box.appendChild(document.createTextNode(NOTICE_TEXT));
        return box;
    }

    // A <select> of accounts; onPick(account) fills the form.
    function picker(id, label, placeholder, accounts, onPick) {
        var select = el('select', { 'class': 'form-control', id: id, 'aria-label': label });
        select.appendChild(el('option', { value: '' }, placeholder));
        accounts.forEach(function (account, index) {
            select.appendChild(el('option', { value: String(index) }, account.role + ' (' + account.username + ')'));
        });
        select.addEventListener('change', function () {
            var account = accounts[Number(select.value)];
            if (account) {
                onPick(account);
            }
        });
        return select;
    }

    function setValue(id, value) {
        var input = document.getElementById(id);
        if (input) {
            input.value = value;
        }
        return input;
    }

    // Provider login (interface/login/login.php): #authUser and #clearPass.
    function providerPage(accounts) {
        var userRow = document.getElementById('standard-auth-username');
        if (!userRow || !document.getElementById('clearPass') || !accounts.length) {
            return;
        }
        var row = el('div', { id: 'demo-role-picker', 'class': userRow.className });
        var label = userRow.querySelector('label');
        var inputBox = userRow.querySelector('input') ? userRow.querySelector('input').parentElement : null;
        var rowLabel = el('label', { 'for': 'demoRole', 'class': label ? label.className : '' }, 'Demo role');
        var box = el('div', { 'class': inputBox && inputBox !== userRow ? inputBox.className : '' });
        box.appendChild(picker('demoRole', 'Demo role', 'Choose a demo role...', accounts, function (account) {
            setValue('authUser', account.username);
            var pass = setValue('clearPass', account.password || '');
            if (!account.password && pass) {
                pass.focus(); // admin: the password is typed, never filled in
            }
        }));
        box.appendChild(el('small', { 'class': 'form-text text-muted' },
            "Synthetic lab accounts only. Admin's password must be typed."));
        row.appendChild(rowLabel);
        row.appendChild(box);
        userRow.parentNode.insertBefore(notice(), userRow);
        userRow.parentNode.insertBefore(row, userRow);
    }

    // Patient portal login (portal/index.php): #uname, #pass, #passaddon.
    function portalPage(accounts) {
        var uname = document.getElementById('uname');
        if (!uname || uname.readOnly || !document.getElementById('pass') || !accounts.length) {
            return;
        }
        var unameRow = uname.closest('.form-group') || uname.parentElement;
        var row = el('div', { id: 'demo-user-picker', 'class': 'form-group' });
        row.appendChild(el('label', { 'for': 'demoPatient' }, 'Demo patient'));
        row.appendChild(picker('demoPatient', 'Demo patient', 'Choose a demo patient...', accounts, function (account) {
            setValue('uname', account.username);
            setValue('pass', account.password || '');
            setValue('passaddon', account.email || '');
        }));
        row.appendChild(el('small', { 'class': 'form-text text-muted' }, 'Synthetic lab patients only.'));
        unameRow.parentNode.insertBefore(notice(), unameRow);
        unameRow.parentNode.insertBefore(row, unameRow);
    }

    function start() {
        fetch('/gt-lab/demo-accounts.json', { credentials: 'same-origin', cache: 'no-store' })
            .then(function (response) {
                return response.ok ? response.json() : null;
            })
            .then(function (config) {
                if (!config) {
                    return;
                }
                providerPage(config.provider || []);
                portalPage(config.portal || []);
            })
            .catch(function () { /* no picker; the normal login form still works */ });
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', start);
    } else {
        start();
    }
}());
