# test/NabComAu/Account_test.rb

require_relative '../helper'

describe NabComAu::Account do
  def account(**args)
    NabComAu::Account.new(**args).tap{|account| account.driver = untouchable_driver}
  end

  # A browser on which the login page's fields and button are stand-ins, and the logout button is present or not as given.
  def login_driver(logged_in:)
    elements = Hash.new{|hash, selector| hash[selector] = StandInElement.new}
    driver = Object.new
    driver.define_singleton_method(:attempt){|&block| block.call}
    driver.define_singleton_method(:get){|url| @url = url}
    driver.define_singleton_method(:url){@url}
    driver.define_singleton_method(:find_element){|how, what| elements[{how => what}]}
    driver.define_singleton_method(:element_present?){|how, what| logged_in}
    [driver, elements]
  end

  def logging_in_account(logged_in:)
    driver, elements = login_driver(logged_in: logged_in)
    account = NabComAu::Account.new(username: 'username', password: 'password')
    account.driver = driver
    account.define_singleton_method(:sleep){|*|}
    account.define_singleton_method(:default_login_timeout){0.1}
    [account, elements]
  end

  def recording_pay(payment_class)
    calls = []
    payment_class.define_singleton_method(:new) do |**payment|
      paying = Object.new
      paying.define_singleton_method(:driver=){|driver| @driver = driver}
      paying.define_singleton_method(:pay) do |**args|
        calls << {driver: @driver, payment: payment, args: args}
        'confirmation number'
      end
      paying
    end
    yield calls
  ensure
    payment_class.singleton_class.remove_method(:new)
  end

  describe "PAGE_SELECTORS" do
    it "gives NAB's login page, its fields and buttons" do
      account = account()
      _(account.send(:login_page_url)).must_equal 'https://ib.nab.com.au/nabib/index.jsp'
      _(account.send(:login_page_username_field_selector)).must_equal({id: 'username'})
      _(account.send(:login_page_password_field_selector)).must_equal({id: 'password'})
      _(account.send(:login_page_submit_button_selector)).must_equal({xpath: "//button[contains(text(), 'Login')]"})
      _(account.send(:logout_button_selector)).must_equal({xpath: "//button[@aria-label='Logout']"})
      _(account.logged_out_selector).must_equal({xpath: "//*[contains(text(), 'You have been successfully logged out.')]"})
    end

    it "gives way to a keyword given to new()" do
      account = account(login_page_url: 'https://example.com/login')
      _(account.send(:login_page_url)).must_equal 'https://example.com/login'
    end

    it "is a Bpay's too" do
      _(NabComAu::Bpay.new.send(:login_page_url)).must_equal 'https://ib.nab.com.au/nabib/index.jsp'
    end
  end

  describe "#initialize" do
    it "is WebAccount's" do
      _(NabComAu::Account.instance_method(:initialize).owner).must_equal WebAccount
    end

    it "takes the browser's options" do
      account = NabComAu::Account.new(browser: :firefox, profile_directory: '/profile', headless: true)
      _(account.send(:browser)).must_equal :firefox
      _(account.instance_variable_get(:@profile_directory)).must_equal '/profile'
      _(account.instance_variable_get(:@headless)).must_equal true
    end

    it "says which keyword is mistyped" do
      error = _{NabComAu::Account.new(brower: :firefox)}.must_raise ArgumentError
      _(error.message).must_match(/brower/)
    end
  end

  describe "#validate_args" do
    it "is WebAccount's" do
      _(NabComAu::Account.instance_method(:validate_args).owner).must_equal WebAccount
      _(NabComAu::Bpay.instance_method(:validate_args).owner).must_equal WebAccount
    end
  end

  describe "#driver=" do
    it "is the browser driven, none being started" do
      driver = untouchable_driver
      account = NabComAu::Account.new
      account.driver = driver
      _(account.driver).must_be_same_as driver
    end
  end

  describe "#login" do
    it "says username is missing, before using the browser" do
      error = _{account(password: 'password').login}.must_raise ArgumentError
      _(error.message).must_equal 'username is missing.'
    end

    it "says password is missing, before using the browser" do
      error = _{account(username: 'username').login}.must_raise ArgumentError
      _(error.message).must_equal 'password is missing.'
    end

    it "says both are missing at once, before using the browser" do
      error = _{account.login}.must_raise ArgumentError
      _(error.message).must_equal 'username, password are missing.'
    end

    it "enters the username and password, submits them, and is logged in once the logout button is there" do
      account, elements = logging_in_account(logged_in: true)
      account.login
      _(account.driver.url).must_equal 'https://ib.nab.com.au/nabib/index.jsp'
      _(elements[{id: 'username'}].typed).must_equal ['username']
      _(elements[{id: 'password'}].typed).must_equal ['password']
      _(elements[{xpath: "//button[contains(text(), 'Login')]"}].clicked?).must_equal true
      _(account.logged_in?).must_equal true
    end

    it "gives up waiting for the logout button after default_login_timeout, not being logged in" do
      account, _elements = logging_in_account(logged_in: false)
      _{account.login}.must_raise Selenium::WebDriver::Error::TimeoutError
      _(account.logged_in?).must_equal false
    end

    it "waits three minutes for the logout button, by default" do
      _(account.send(:default_login_timeout)).must_equal 180
    end

    it "is aliased as logon" do
      _(NabComAu::Account.instance_method(:logon)).must_equal(NabComAu::Account.instance_method(:login))
    end
  end

  describe "#logout" do
    it "presses Yes on NAB's confirmation after the logout button, and is logged out once the logged-out notice is there" do
      clicks = []
      driver = Object.new
      driver.define_singleton_method(:find_element) do |how, what|
        element = Object.new
        element.define_singleton_method(:click){clicks << {how => what}}
        element
      end
      driver.define_singleton_method(:element_present?){|how, what| true}
      account = NabComAu::Account.new
      account.driver = driver
      account.instance_variable_set(:@logged_in, true)
      account.logout
      _(clicks).must_equal [NabComAu::Account::PAGE_SELECTORS[:logout_button_selector], NabComAu::Account::LOGOUT_CONFIRMATION_BUTTON_SELECTOR]
      _(account.logged_in?).must_equal false
    end

    it "says the logged-out selector is missing, before using the browser" do
      account = account(logged_out_selector: nil)
      account.define_singleton_method(:page_selectors){super().merge(logged_out_selector: nil)}
      error = _{account.logout}.must_raise ArgumentError
      _(error.message).must_equal 'logged_out_selector is missing.'
    end

    it "is aliased as logoff" do
      _(NabComAu::Account.instance_method(:logoff)).must_equal(NabComAu::Account.instance_method(:logout))
    end
  end

  describe "#bpay" do
    it "pays with the account's browser" do
      recording_pay(NabComAu::Bpay) do |calls|
        account = account(username: 'username', password: 'password')
        account.bpay(source_bank_account_name_or_number: 'Everyday Account', biller_name_or_code: '1234', customer_reference_number: '5678', amount: '1.00')
        _(calls.size).must_equal 1
        _(calls.first[:driver]).must_be_same_as account.driver
        _(calls.first[:payment]).must_equal({source_bank_account_name_or_number: 'Everyday Account', biller_name_or_code: '1234', customer_reference_number: '5678', amount: '1.00'})
        _(calls.first[:args]).must_equal({})
      end
    end
  end

  describe "#transfer" do
    it "pays with the account's browser, returning what Transfer#pay does" do
      recording_pay(NabComAu::Transfer) do |calls|
        account = account(username: 'username', password: 'password')
        result = account.transfer(source_bank_account_name_or_number: 'Everyday Account', payee_bsb: '062-000', payee_bank_account_number: '12345678', note: 'Rent', amount: '1.00')
        _(calls.size).must_equal 1
        _(calls.first[:driver]).must_be_same_as account.driver
        _(calls.first[:payment]).must_equal({source_bank_account_name_or_number: 'Everyday Account', payee_bsb: '062-000', payee_bank_account_number: '12345678', note: 'Rent', amount: '1.00'})
        _(result).must_equal 'confirmation number'
      end
    end
  end

  describe "#download_statements" do
    it "downloads with the account's browser into its download directory, returning what Statements#download does" do
      calls = []
      NabComAu::Statements.define_singleton_method(:new) do |**statement|
        downloading = Object.new
        downloading.define_singleton_method(:download_directory=){|directory| @download_directory = directory}
        downloading.define_singleton_method(:driver=){|driver| @driver = driver}
        downloading.define_singleton_method(:download) do |**args|
          calls << {driver: @driver, download_directory: @download_directory, statement: statement, args: args}
          ['statement.pdf']
        end
        downloading
      end
      account = account(username: 'username', password: 'password', download_directory: '~/statements')
      result = account.download_statements(account_name_or_number: 'Everyday', date_range: 'Last 3 months')
      _(calls.size).must_equal 1
      _(calls.first[:driver]).must_be_same_as account.driver
      _(calls.first[:download_directory]).must_equal File.expand_path('~/statements')
      _(calls.first[:statement]).must_equal({account_name_or_number: 'Everyday', account_number: nil, date_range: 'Last 3 months'})
      _(calls.first[:args]).must_equal({})
      _(result).must_equal ['statement.pdf']
    ensure
      NabComAu::Statements.singleton_class.remove_method(:new)
    end

    it "says only one of account_name_or_number and account_number can be given, before using the browser" do
      error = _{account.download_statements(account_name_or_number: 'Everyday', account_number: '111111111')}.must_raise ArgumentError
      _(error.message).must_equal 'Only one of account_name_or_number and account_number can be given.'
    end

    it "is aliased as statements" do
      _(NabComAu::Account.instance_method(:statements)).must_equal(NabComAu::Account.instance_method(:download_statements))
    end
  end
end
