# NabComAu/Account.rb
# NabComAu::Account

require 'webaccount'

module NabComAu

  autoload :Bpay, File.join(__dir__, 'Bpay')
  autoload :Statements, File.join(__dir__, 'Statements')
  autoload :Transfer, File.join(__dir__, 'Transfer')

  class Account < WebAccount
    PAGE_SELECTORS = {
      login_page_url: 'https://ib.nab.com.au/nabib/index.jsp',
      login_page_username_field_selector: {id: 'username'},
      login_page_password_field_selector: {id: 'password'},
      login_page_submit_button_selector: {xpath: "//button[contains(text(), 'Login')]"},
      logout_button_selector: {xpath: "//button[@aria-label='Logout']"},
      logged_out_selector: {xpath: "//*[contains(text(), 'You have been successfully logged out.')]"}
    }
    LOGOUT_CONFIRMATION_BUTTON_SELECTOR = {xpath: "//*[@role='dialog']//button[normalize-space()='Yes, log out']"}

    attr_writer :driver

    def login(username: nil, password: nil)
      @logged_in = false
      username ||= self.username
      password ||= self.password
      validate_args(username: username, password: password)
      driver.attempt do
        get_login_page
        sleep 1
        enter_username(username)
        sleep 2
        enter_password(password)
        sleep 3
        login_page_submit_button.click
      end
      @logged_in = login_wait.until do
        driver.element_present?(logout_button_selector.keys.first, logout_button_selector.values.first)
      end
    end
    alias_method :logon, :login

    # NAB asks whether to log out, between the logout button and the logged-out page, where WebAccount's logout has no step.
    def logout
      validate_args(logged_out_selector: logged_out_selector)
      logout_button.click
      find(LOGOUT_CONFIRMATION_BUTTON_SELECTOR).click
      if logged_out?
        @logged_in = false
      end
    end
    alias_method :logoff, :logout

    def bpay(source_bank_account_name_or_number:, biller_name_or_code:, customer_reference_number:, amount:)
      bpay = Bpay.new(
        source_bank_account_name_or_number: source_bank_account_name_or_number,
        biller_name_or_code: biller_name_or_code,
        customer_reference_number: customer_reference_number,
        amount: amount
      )
      bpay.driver = driver
      bpay.pay
    end

    def transfer(source_bank_account_name_or_number: nil, payee_bsb: nil, payee_bank_account_number: nil, note: nil, amount: nil)
      transfer = Transfer.new(
        source_bank_account_name_or_number: source_bank_account_name_or_number,
        payee_bsb: payee_bsb,
        payee_bank_account_number: payee_bank_account_number,
        note: note,
        amount: amount
      )
      transfer.driver = driver
      transfer.pay
    end

    def download_statements(account_name_or_number: nil, account_number: nil, date_range: nil)
      statements = Statements.new(account_name_or_number: account_name_or_number, account_number: account_number, date_range: date_range)
      statements.download_directory = download_directory
      statements.driver = driver
      statements.download
    end
    alias_method :statements, :download_statements

    private

    # For logging in: the code sent by SMS, as well as the authentication and the redirect.
    def default_login_timeout
      180
    end

    def login_wait
      @login_wait ||= Selenium::WebDriver::Wait.new(timeout: default_login_timeout)
    end

    # payment pages

    # Until the form inside host_selector's shadow root holds ready_selector, a shadow root not yet being attached included.
    def form(host_selector, ready_selector)
      form_wait.until do
        form = driver.find_element(css: host_selector).shadow_root
        form unless form.find_elements(css: ready_selector).empty?
      end
    end

    def form_wait
      @form_wait ||= Selenium::WebDriver::Wait.new(
        timeout: default_wait_timeout,
        ignore: [Selenium::WebDriver::Error::NoSuchElementError, Selenium::WebDriver::Error::NoSuchShadowRootError]
      )
    end

    # Opens the combobox, and clicks the one option for which the block is true.
    def choose(form, combobox_id, description, &matches)
      only_match(open_options(form, combobox_id).select{|option| matches.call(option_lines(option))}, description).click
    end

    def open_options(form, combobox_id)
      form.find_element(css: "##{combobox_id}").click
      driver_wait.until{form.find_elements(css: "##{combobox_id}-listbox [role=option]").then{|options| options unless options.empty?}}
    end

    def only_match(matching, description)
      raise "Can't find #{description}." if matching.empty?
      raise "More than one matches #{description}." if matching.size > 1
      matching.first
    end

    def option_lines(option)
      option.text.lines.map(&:strip).reject(&:empty?)
    end

    def choose_account(form, name_or_number)
      choose(form, 'fromAccount', "the account #{name_or_number}"){|lines| account?(lines, name_or_number)}
    end

    def enter(field, value)
      field.clear
      field.send_keys(value)
    end

    # Next, then Pay now on the page confirming it, unless NAB says what's wrong with the form instead; returns the receipt's confirmation number.
    def submit_payment(host_selector)
      form(host_selector, '#paymentForm-next').find_element(css: '#paymentForm-next').click
      confirmation = form(host_selector, '#paymentConfirm-payNow, [role=alert]')
      refused = confirmation.find_elements(css: '[role=alert]').first
      raise refused.text.gsub(/\s*\n\s*/, ' ') if refused
      confirmation.find_element(css: '#paymentConfirm-payNow').click
      receipt_detail(form(host_selector, '#paymentReceipt-makeAnotherPayment'), 'Confirmation number')
    end

    # Each term's detail is the first dd after its dt, the last line of which is the detail as shown.
    def receipt_detail(receipt, term)
      index = receipt.find_elements(css: 'dt').map(&:text).index(term)
      raise "Can't find the receipt's #{term}." unless index
      option_lines(receipt.find_elements(css: 'dt + dd')[index]).last
    end

    # An account's option is its name, then its BSB and account number, as '123-456 123456789'. A number is matched with or without the BSB, ignoring dashes and spaces.
    def account?(lines, name_or_number)
      name, bsb_and_number = lines
      if name_or_number.match?(/[a-zA-Z]/)
        name == name_or_number
      else
        digits = name_or_number.delete('^0-9')
        [bsb_and_number.to_s, bsb_and_number.to_s.split.last.to_s].map{|number| number.delete('^0-9')}.include?(digits)
      end
    end
  end
end
