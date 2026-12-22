# test/NabComAu/Statements_test.rb

require 'tmpdir'
require_relative '../helper'

describe NabComAu::Statements do
  ACCOUNT_OPTIONS = [
    "Everyday\nb s b 0 0 0 0 0 0,\n000-000\nAccount number 1 1 1 1 1 1 1 1 1,\n111111111",
    "Savings\nb s b 0 0 0 0 0 0,\n000-000\nAccount number 2 2 2 2 2 2 2 2 2,\n222222222",
    "Closed account\nAccount number 3 3 3 3 3 3 3 3 3,\n333333333"
  ]

  # A statement's row, whose checkbox the Download Selected button reads.
  class StandInRow < StandInForm
    attr_reader :text, :checkbox

    def initialize(date)
      @text = date
      @checkbox = StandInCheckbox.new
      super('input[type=checkbox]' => @checkbox)
    end
  end

  class StandInCheckbox
    attr_reader :clicks

    def initialize
      @clicks = 0
    end

    def click; @clicks += 1; end
    def ticked?; @clicks.odd?; end
  end

  # An option of a list, which is on the page before the list is opened, as NAB's are, but has no text until a moment after: the list shows on the second look once open. Once chosen, it is taken only when the list has closed, on the second look after the click.
  class StandInOption < StandInElement
    def initialize(text:, list:)
      super(text: text)
      @list = list
    end

    def text
      return '' unless @list[:open].call
      return super if @list[:shown]
      @list[:shown] = true
      ''
    end

    def displayed?
      return true unless clicked?
      return false if @list[:taken]
      @list[:taken] = true
    end
  end

  class StandInButton
    def initialize(enabled: true, &on_click)
      @enabled = enabled
      @on_click = on_click
    end

    def click; @on_click&.call; end
    def displayed?; true; end
    def enabled?; @enabled; end
  end

  # The search results, a page of rows at a time, which download each ticked statement into download_directory as NAB names it. A search made before the choices are taken finds only the most recent.
  def results(pages, download_directory, failures)
    elements = {}
    results = StandInForm.new(elements)
    show_page = lambda do |index|
      rows = pages[index].map{|date| StandInRow.new(date)}
      elements['tbody tr[data-testid=dynamic-table-row]'] = rows
      elements['button[aria-label="next page"]'] = [StandInButton.new(enabled: index < pages.size - 1){show_page.call(index + 1)}]
      elements['#downloadSelected-form-button'] = StandInButton.new do
        rows.select{|row| row.checkbox.ticked?}.each do |row|
          File.write(File.join(download_directory, "1111-#{row.text.delete(' ')}-statement.pdf"), '%PDF')
        end
      end
    end
    search = lambda do |choices_taken|
      pages = [pages.first.first(1)] unless choices_taken
      show_page.call(0)
      if failures.positive?
        failures -= 1
        elements['#DynamicResulOperationInternal-Error-Modal-ButtonClose'] = StandInButton.new{elements.delete('#DynamicResulOperationInternal-Error-Modal-ButtonClose')}
        elements.delete('thead tr[data-testid=dynamic-table-row]')
      else
        elements['thead tr[data-testid=dynamic-table-row]'] = StandInElement.new
      end
    end
    [results, search]
  end

  # Statements on a stand-in statements page, with the accounts and pages of statements given, failing the first failures searches.
  def statements(pages: [['16 December 2026', '9 December 2026']], failures: 0, statement: {})
    download_directory = Dir.mktmpdir
    results, search = results(pages, download_directory, failures)
    host = Object.new
    host.define_singleton_method(:shadow_root){results}
    account_toggle = StandInElement.new
    date_toggle = StandInElement.new
    account_list = {open: account_toggle.method(:clicked?)}
    date_list = {open: date_toggle.method(:clicked?)}
    elements = {
      '#accountStatementsSearchBtn' => StandInButton.new{search.call(account_list[:taken] && date_list[:taken])},
      '#dropdown-toggle-button-accountDropdownList' => account_toggle,
      '#dropdown-listbox-accountDropdownList [role=option]' => ACCOUNT_OPTIONS.map{|text| StandInOption.new(text: text, list: account_list)},
      '#dropdown-toggle-button-dateDropDown' => date_toggle,
      '#dropdown-listbox-dateDropDown [role=option]' => NabComAu::Statements::DATE_RANGES.map{|text| StandInOption.new(text: text, list: date_list)},
      'nx-documents-miniapp' => host
    }
    statements = NabComAu::Statements.new(**statement)
    statements.download_directory = download_directory
    statements.driver = stand_in_driver('account-statements', StandInForm.new(elements))
    statements.define_singleton_method(:default_wait_timeout){0.5}
    statements.define_singleton_method(:default_download_timeout){0.5}
    [statements, elements, download_directory]
  end

  def clicked(elements, list)
    elements[list].select(&:clicked?).map{|option| option.text.lines.first.strip}
  end

  describe "#download" do
    it "goes to NAB's statements page" do
      statements, _elements, _download_directory = statements()
      statements.download(account_name_or_number: 'Everyday')
      _(statements.driver.urls).must_equal ['https://ib.nab.com.au/secure/digital/account-statements']
    end

    it "chooses the account by name, and the date range given" do
      statements, elements, _download_directory = statements()
      statements.download(account_name_or_number: 'Savings', date_range: 'Last 12 months')
      _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Savings']
      _(clicked(elements, '#dropdown-listbox-dateDropDown [role=option]')).must_equal ['Last 12 months']
    end

    it "chooses the account by its number, with or without its BSB" do
      ['222222222', '000-000 222222222', '000000222222222'].each do |number|
        statements, elements, _download_directory = statements()
        statements.download(account_name_or_number: number)
        _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Savings']
      end
    end

    it "chooses the account by account_number" do
      statements, elements, _download_directory = statements()
      statements.download(account_number: '222222222')
      _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Savings']
    end

    it "chooses the account_number given to download() over the account given to new()" do
      statements, elements, _download_directory = statements(statement: {account_name_or_number: 'Everyday'})
      statements.download(account_number: '222222222')
      _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Savings']
    end

    it "chooses a closed account, which has no BSB, by its number" do
      statements, elements, _download_directory = statements()
      statements.download(account_name_or_number: '333333333')
      _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Closed account']
    end

    it "chooses the most recent, where no date range is given" do
      statements, elements, _download_directory = statements()
      statements.download(account_name_or_number: 'Everyday')
      _(clicked(elements, '#dropdown-listbox-dateDropDown [role=option]')).must_equal ['Most recent']
    end

    it "downloads each statement, returning the files oldest first" do
      statements, _elements, download_directory = statements()
      paths = statements.download(account_name_or_number: 'Everyday')
      _(paths).must_equal ['1111-9December2026-statement.pdf', '1111-16December2026-statement.pdf'].map{|name| File.join(download_directory, name)}
    end

    it "downloads every page of statements" do
      statements, _elements, _download_directory = statements(pages: [['16 December 2026', '9 December 2026'], ['2 December 2026']])
      paths = statements.download(account_name_or_number: 'Everyday')
      _(paths.map{|path| File.basename(path)}).must_equal ['1111-2December2026-statement.pdf', '1111-9December2026-statement.pdf', '1111-16December2026-statement.pdf']
    end

    it "returns no files where there are no statements" do
      statements, _elements, _download_directory = statements(pages: [[]])
      _(statements.download(account_name_or_number: 'Everyday')).must_equal []
    end

    it "searches only once NAB has taken the date range chosen" do
      statements, _elements, _download_directory = statements()
      paths = statements.download(account_name_or_number: 'Savings', date_range: 'Last 6 months')
      _(paths.size).must_equal 2
    end

    it "searches again where NAB fails a search once" do
      statements, _elements, _download_directory = statements(failures: 1)
      _(statements.download(account_name_or_number: 'Everyday').size).must_equal 2
    end

    it "raises where NAB fails a search twice" do
      statements, _elements, _download_directory = statements(failures: 2)
      error = _{statements.download(account_name_or_number: 'Everyday')}.must_raise RuntimeError
      _(error.message).must_equal "NAB couldn't find the statements: Something went wrong."
    end

    it "raises, downloading nothing, where the account isn't in the list" do
      statements, _elements, download_directory = statements()
      error = _{statements.download(account_name_or_number: 'cheque')}.must_raise RuntimeError
      _(error.message).must_equal "Can't find the account cheque."
      _(Dir.children(download_directory)).must_be_empty
    end

    it "raises, before using the browser, for a date range NAB doesn't offer" do
      statements = NabComAu::Statements.new
      statements.driver = untouchable_driver
      error = _{statements.download(account_name_or_number: 'Everyday', date_range: 'Last 3 weeks')}.must_raise ArgumentError
      _(error.message).must_match(/\ANAB offers no date range Last 3 weeks\. It offers: Most recent, /)
    end

    it "says the account is missing, before using the browser" do
      statements = NabComAu::Statements.new
      statements.driver = untouchable_driver
      error = _{statements.download}.must_raise ArgumentError
      _(error.message).must_equal 'account_name_or_number is missing.'
    end

    it "says only one of account_name_or_number and account_number can be given, before using the browser" do
      statements = NabComAu::Statements.new
      statements.driver = untouchable_driver
      error = _{statements.download(account_name_or_number: 'Everyday', account_number: '111111111')}.must_raise ArgumentError
      _(error.message).must_equal 'Only one of account_name_or_number and account_number can be given.'
    end

    it "takes the account_number given to new()" do
      statements, elements, _download_directory = statements(statement: {account_number: '222222222'})
      statements.download
      _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Savings']
    end

    it "takes the account and date range given to new()" do
      statements, elements, _download_directory = statements(statement: {account_name_or_number: 'Savings', date_range: 'Last 6 months'})
      statements.download
      _(clicked(elements, '#dropdown-listbox-accountDropdownList [role=option]')).must_equal ['Savings']
      _(clicked(elements, '#dropdown-listbox-dateDropDown [role=option]')).must_equal ['Last 6 months']
    end
  end
end
