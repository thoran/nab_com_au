# NabComAu/Statements.rb
# NabComAu::Statements

module NabComAu
  class Statements < NabComAu::Account
    STATEMENTS_PAGE_URL = 'https://ib.nab.com.au/secure/digital/account-statements'
    FORM_SELECTOR = 'account-statements'
    RESULTS_SELECTOR = 'nx-documents-miniapp'
    DATE_RANGES = [
      'Most recent',
      'Last 7 days',
      'Last 14 days',
      'Last 1 month',
      'Last 2 months',
      'Last 3 months',
      'Last 6 months',
      'Last 9 months',
      'Last 12 months',
      'This financial year',
      'Last financial year'
    ]
    ROW_SELECTOR = 'tbody tr[data-testid=dynamic-table-row]'
    CHECKBOX_SELECTOR = 'input[type=checkbox]'
    DOWNLOAD_BUTTON_SELECTOR = '#downloadSelected-form-button'
    NEXT_PAGE_SELECTOR = 'button[aria-label="next page"]'
    ERROR_BUTTON_SELECTOR = '#DynamicResulOperationInternal-Error-Modal-ButtonClose'
    RESULTS_READY_SELECTOR = "thead tr[data-testid=dynamic-table-row], #{ERROR_BUTTON_SELECTOR}"

    def download(account_name_or_number: nil, account_number: nil, date_range: nil)
      account_name_or_number = one_account(account_name_or_number, account_number) || @account_name_or_number
      date_range ||= @date_range || DATE_RANGES.first
      validate_args(account_name_or_number: account_name_or_number)
      validate_date_range(date_range)
      driver.get(STATEMENTS_PAGE_URL)
      choose_statements_account(account_name_or_number)
      choose_date_range(date_range)
      download_every_page(search).reverse
    end

    private

    def initialize(account_name_or_number: nil, account_number: nil, date_range: nil)
      @account_name_or_number = one_account(account_name_or_number, account_number)
      @date_range = date_range
    end

    def one_account(account_name_or_number, account_number)
      raise ArgumentError, 'Only one of account_name_or_number and account_number can be given.' if account_name_or_number && account_number
      account_name_or_number || account_number
    end

    def validate_date_range(date_range)
      return if DATE_RANGES.include?(date_range)
      raise ArgumentError, "NAB offers no date range #{date_range}. It offers: #{DATE_RANGES.join(', ')}."
    end

    def statements_form
      form(FORM_SELECTOR, '#accountStatementsSearchBtn')
    end

    def choose_statements_account(account_name_or_number)
      options = open_dropdown(statements_form, 'accountDropdownList')
      matching = options.select{|option| statements_account?(option_lines(option), account_name_or_number)}
      choose_option(only_match(matching, "the account #{account_name_or_number}"))
    end

    def choose_date_range(date_range)
      options = open_dropdown(statements_form, 'dateDropDown')
      matching = options.select{|option| option_lines(option).first == date_range}
      choose_option(only_match(matching, "the date range #{date_range}"))
    end

    # The options are on the page before the list opens, but have no text until they're shown.
    def open_dropdown(form, name)
      form.find_element(css: "#dropdown-toggle-button-#{name}").click
      driver_wait.until do
        options = form.find_elements(css: "#dropdown-listbox-#{name} [role=option]")
        options unless options.empty? || options.any?{|option| option.text.empty?}
      end
    end

    # NAB shows a choice at once, but searches by the previous one until the list has finished closing.
    def choose_option(option)
      option.click
      driver_wait.until{!option.displayed?}
    end

    # NAB sometimes fails a search with "Something went wrong", which searching again gets past.
    def search(attempts = 2)
      statements_form.find_element(css: '#accountStatementsSearchBtn').click
      results = results_wait.until{results_ready(statements_form)}
      failed = results.find_elements(css: ERROR_BUTTON_SELECTOR).first
      return results unless failed
      failed.click
      raise "NAB couldn't find the statements: Something went wrong." if attempts <= 1
      search(attempts - 1)
    end

    def results_ready(form)
      results = form.find_element(css: RESULTS_SELECTOR).shadow_root
      results unless results.find_elements(css: RESULTS_READY_SELECTOR).empty?
    end

    def results_wait
      @results_wait ||= Selenium::WebDriver::Wait.new(
        timeout: default_wait_timeout,
        ignore: [Selenium::WebDriver::Error::NoSuchElementError, Selenium::WebDriver::Error::NoSuchShadowRootError]
      )
    end

    def download_every_page(results)
      paths = []
      loop do
        statement_rows(results).each{|row| paths << download_row(results, row, paths)}
        break unless next_page(results)
      end
      paths
    end

    def statement_rows(results)
      results.find_elements(css: ROW_SELECTOR).reject{|row| row.find_elements(css: CHECKBOX_SELECTOR).empty?}
    end

    # Each statement is ticked and downloaded alone, so as each file is known as it arrives, and then unticked.
    def download_row(results, row, downloaded)
      checkbox = row.find_element(css: CHECKBOX_SELECTOR)
      checkbox.click
      since = Time.now
      results.find_element(css: DOWNLOAD_BUTTON_SELECTOR).click
      path = download_wait.until{newest_download(since: since, extension: 'pdf').then{|file| file unless downloaded.include?(file)}}
      checkbox.click
      path
    end

    def next_page(results)
      button = results.find_elements(css: NEXT_PAGE_SELECTOR).find{|button| button.displayed? && button.enabled?}
      return false unless button
      first_row = statement_rows(results).first&.text
      button.click
      driver_wait.until{statement_rows(results).first&.text != first_row}
    end

    # predicate methods

    # An account's option is its name, then its BSB and account number, as '000-000' and '123456789', among text for screen readers. A closed account has no BSB.
    def statements_account?(lines, name_or_number)
      if name_or_number.match?(/[a-zA-Z]/)
        lines.first == name_or_number
      else
        bsb = lines.find{|line| line.match?(/\A\d{3}-\d{3}\z/)}.to_s
        number = lines.find{|line| line.match?(/\A\d+\z/)}.to_s
        digits = name_or_number.delete('^0-9')
        [number, bsb + number].map{|candidate| candidate.delete('^0-9')}.include?(digits)
      end
    end
  end
end
