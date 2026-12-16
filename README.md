# nab_com_au

## Description

Log into NAB Internet Banking (ib.nab.com.au) and pay a saved biller by BPAY from an account, via Selenium WebDriver and WebAccount.

## Installation

Add this line to your application's Gemfile:
```ruby
gem 'nab_com_au'
```
And then execute:
```shell
$ bundle
```
Or install it yourself as:
```shell
$ gem install nab_com_au
```

## Usage

### Paying a bill by BPAY
```ruby
  require 'nab_com_au'

  nab_account = NabComAu::Account.new(username: nab_id, password: password)
  nab_account.login
  confirmation_number = nab_account.bpay(
    source_bank_account_name_or_number: 'Everyday Account',
    biller_name_or_code: '1234',
    customer_reference_number: '5678',
    amount: '1.00'
  )
  nab_account.shutdown # Logs out, and quits the browser.
```
The payment is made: `bpay` fills in NAB's BPAY page, goes on to the page confirming it, presses Pay now, and returns the confirmation number from NAB's receipt. NAB says this isn't yet confirmation that the biller has the money, which is when its Payment list shows the payment as Paid.

The account paid from is picked from the list by its name, or by its number, given with or without its BSB, and with or without dashes: `'123456789'`, `'12-345-6789'` or `'083-001 123456789'`.

The biller is one of those saved in NAB Internet Banking. Given as digits, it's the saved biller with that biller code, whatever zeros lead it, and where more than one has the code, the one with the customer reference number given. Given otherwise, it's the saved biller of that name, whatever its case. Where there's no such biller, `bpay` raises before paying; NAB offers no other biller without adding it first.

Where NAB refuses the payment, such as for an amount less than the biller's minimum, `bpay` raises with NAB's message.

### Credentials

The username is the NAB ID. It and the password are given, or set afterwards:
```ruby
  nab_account = NabComAu::Account.new(username: nab_id, password: password)
  nab_account.username, nab_account.password = nab_id, password
```
Where either is missing, `login` raises ArgumentError before starting the browser, naming every one missing. `bpay` does the same for the payment's details.

NAB then sends a code by SMS, which is entered in the browser: `login` waits up to three minutes for it, and for the accounts to appear, so the browser can't be headless.

### The browser

The browser is WebAccount's: Chrome, unless `browser: :firefox` is given. Given a `profile_directory`, it's started with that profile, kept between runs; without one, each run has a new, temporary profile.
```ruby
  NabComAu::Account.new(profile_directory: '~/path/to/profile')
  NabComAu::Account.new(browser: :firefox, profile_directory: '~/path/to/firefox-profile')
```
`headless:`, `window_size:` and `user_agent:` are passed to WebAccount too.

## Limitations

NAB rebuilt Internet Banking in 2026, its pages now under `ib.nab.com.au/secure/digital/`, each form inside a shadow root. `bpay` works on the rebuilt site from 0.6.0 on. In 0.5.0 and earlier it fails at its first step, the pages it looked for being gone.

Transfers aren't made yet: `transfer` raises NotImplementedError.

The selectors were taken from the live site, and a change to it will break them. Each key of `NabComAu::Account::PAGE_SELECTORS` is also a keyword of `new`, and has a setter, either of which wins over NAB's, so as a selector which has changed can be given without waiting for a new version:
```ruby
  NabComAu::Account.new(login_page_submit_button_selector: {id: 'loginButton'})
  nab_account.logged_out_selector = {xpath: "//*[contains(text(), 'logged out')]"}
```

The tests cover only what doesn't depend on NAB's site, and never submit a payment.

## Contributing

1. Fork it: https://github.com/thoran/nab_com_au/fork
2. Create your feature branch: `git checkout -b my-new-feature`
3. Commit your changes: `git commit -am 'Add some feature'`
4. Push to the branch: `git push origin my-new-feature`
5. Create a new pull request
