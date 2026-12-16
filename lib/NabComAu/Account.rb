# NabComAu/Account.rb
# NabComAu::Account

# Notes:
# 1. Searching by BPay biller code produces a substring match, hence even if the biller code is complete and correct, then an extra step is required.
# 2. new() is WebAccount's: it takes the browser's options, such as browser:, profile_directory: and headless:, and NAB's pages come from PAGE_SELECTORS, unless a keyword is given in place of one.
# 3. NAB's logout button appears twice, as text and as an icon, each with the id logoutInternetBanking, so as the text one is chosen by its label.
# 4. login() waits for the logout button for as long as default_login_timeout, so as the code NAB sends by SMS can be entered in the browser.
# 5. NAB's payment pages are each a form inside a shadow root, its lists of accounts, billers and payees opened as comboboxes, and are confirmed on a page of their own.

require 'webaccount'

module NabComAu

  autoload :Bpay, File.join(__dir__, 'Bpay')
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

    def transfer(source_bank_account_name_or_number: nil, target_bsb: nil, target_bank_account_number: nil, note: nil, amount: nil)
      transfer = Transfer.new(
        source_bank_account_name_or_number: source_bank_account_name_or_number,
        target_bsb: target_bsb,
        target_bank_account_number: target_bank_account_number,
        note: note,
        amount: amount
      )
      transfer.driver = driver
      transfer.pay
    end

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
  end
end
