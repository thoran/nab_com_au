# nab\_com\_au

## Description

Log into NAB Internet Banking (ib.nab.com.au), pay a saved biller by BPAY or a saved payee by Pay anyone, and download statements, via Selenium WebDriver and the [WebAccount](https://github.com/thoran/webaccount) gem.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'nab_com_au'
```

And then execute:

```shell
$ bundle install
```

Or install it yourself as:

```shell
$ gem install nab_com_au
```

## Usage

### Instantiation

#### With implicit defaults

```ruby
  require 'nab_com_au'

  NabComAu::Account.new(
    username: nab_id,
    password: password
    # browser: :chrome,
    # download_directory: '~/Downloads'
  )
```

#### With explicit values

```ruby
  require 'nab_com_au'

  NabComAu::Account.new(
    username: nab_id,
    password: password,
    browser: :firefox,
    profile_directory: '~/path/to/firefox-profile',
    download_directory: '~/some_dir',
    window_size: [1280, 800]
  )
```

`new` also takes `headless:` and `user_agent:`.

The username and password can be set after `new` at any time, and the browser options until the browser starts at `login`. After that, only `window_size` can be changed, and the other browser options raise `WebAccount::BrowserStarted`.

### Logging in

Supply the arguments up front:

```ruby
  require 'nab_com_au'

  nab_account = NabComAu::Account.new(username: nab_id, password: password)
  nab_account.login
```

Or construct first, then supply the credentials and browser options by employing setters before logging in:

```ruby
  require 'nab_com_au'

  nab_account = NabComAu::Account.new
  nab_account.username = nab_id
  nab_account.password = password
  nab_account.browser = :firefox
  nab_account.profile_directory = '~/path/to/firefox-profile'
  nab_account.login
```

Note that without a `profile_directory` value being set, each run has a new, temporary profile. Also, NAB may send a code by SMS, which is entered in the browser: `login` waits up to three minutes for it, and for the accounts to appear, so the browser can't be headless where NAB asks for one.

### Paying a bill by BPAY

```ruby
  confirmation_number = nab_account.bpay(
    source_bank_account_name_or_number: 'Everyday Account',
    biller_name_or_code: '1234',
    customer_reference_number: '5678',
    amount: '1.00'
  )
```

A BPAY payment is made on NAB's BPAY page and returns the confirmation number. NAB says this isn't yet confirmation that the biller has the money, which is when its Payment list shows the payment as Paid.

The account paid from is picked from the list by its name, or by its number, given with or without its BSB, and with or without dashes: `'123456789'`, `'12-345-6789'`, or `'083-001 123456789'`.

The biller is one of those saved in NAB Internet Banking. Given as digits, it's the saved biller with that biller code, whatever zeros lead it. Given otherwise, it's the saved biller of that name, whatever its case. Where more than one has the code or name, it's the one with the customer reference number given. Where there's no such biller, `bpay` raises before paying; NAB offers no other biller without adding it first.

Where NAB refuses the payment, such as for an amount less than the biller's minimum, `bpay` raises with NAB's message.

### Making a transfer

```ruby
  confirmation_number = nab_account.transfer(
    source_bank_account_name_or_number: 'Everyday Account',
    payee_bsb: '062-000',
    payee_bank_account_number: '12345678',
    note: 'Rent',
    amount: '1.00'
  )
```

A transfer is made on NAB's Pay anyone page and returns the confirmation number.

The payee is the saved payee with the BSB and account number given, with or without dashes and spaces. Where there's no such payee, `transfer` raises before paying.

The note is the payment's reference. Where none is given, NAB uses the payee's name.

### Downloading statements

```ruby
  paths = nab_account.download_statements(
    account_name_or_number: 'Everyday Account',
    date_range: 'Last 3 months'
  )
```

`download_statements`, or `statements` for short, downloads every statement NAB finds for the account in the date range into the download directory, and returns their paths, oldest first. NAB names each file by the last four digits of the account number and the statement's date, as `1111-20260924-statement.pdf`.

The account is picked as for `bpay`, a closed account by its number. It can be given as `account_number:` instead of `account_name_or_number:`, but not as both, which raises. The date range is one of NAB's: `'Most recent'`, the default, `'Last 7 days'`, `'Last 14 days'`, `'Last 1 month'`, `'Last 2 months'`, `'Last 3 months'`, `'Last 6 months'`, `'Last 9 months'`, `'Last 12 months'`, `'This financial year'`, or `'Last financial year'`. Any other raises before the browser is used.

Where NAB finds no statements, `download_statements` returns an empty list. Where NAB fails the search twice running, it raises.

### Logging out

```ruby
  nab_account.shutdown # Logs out, and quits the browser.
```

## Limitations

NAB redesigned parts of Internet Banking in 2026, its pages now under `ib.nab.com.au/secure/digital/`, each form inside a shadow root, which plain searches of the page don't reach. `bpay` works on the redesigned pages from 0.6.0 on. In 0.5.0 and earlier it fails at its first step, the pages it looked for being gone. `transfer` makes transfers from 0.7.0 on, and `statements` downloads statements from 0.8.0 on, as does `download_statements` from 0.9.0 on.

The selectors were taken from the live site, and a change to it will break them. Each key of `NabComAu::Account::PAGE_SELECTORS` is also a keyword of `new`, and has a setter, either of which wins over NAB's, so as a selector which has changed can be given without waiting for a new version:

```ruby
  nab_account = NabComAu::Account.new(login_page_submit_button_selector: {id: 'loginButton'})
  nab_account.logged_out_selector = {xpath: "//*[contains(text(), 'logged out')]"}
```

NAB's logout button appears twice, as text and as an icon, sharing an id, so as the text one is chosen by its label.

The tests cover only what doesn't depend on NAB's site, and never submit a payment. The browser, NAB's pages, the payments `bpay` and `transfer` make, and the statements `download_statements` downloads are stand-ins, which record what's done to them, so as nothing is sent anywhere.

## Contributing

1. Fork it: https://github.com/thoran/nab_com_au/fork
2. Create your feature branch: `git checkout -b my-new-feature`
3. Commit your changes: `git commit -am 'Add some feature'`
4. Push to the branch: `git push origin my-new-feature`
5. Create a new pull request
