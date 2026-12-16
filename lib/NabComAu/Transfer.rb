# NabComAu/Transfer.rb
# NabComAu::Transfer

module NabComAu
  class Transfer < NabComAu::Account
    PAY_ANYONE_PAGE_URL = 'https://ib.nab.com.au/secure/digital/pay-anyone'
    FORM_SELECTOR = 'nab-payanyone'

    def pay(source_bank_account_name_or_number: nil, payee_bsb: nil, payee_bank_account_number: nil, note: nil, amount: nil)
      source_bank_account_name_or_number ||= @source_bank_account_name_or_number
      payee_bsb ||= @payee_bsb
      payee_bank_account_number ||= @payee_bank_account_number
      note ||= @note
      amount ||= @amount
      validate_args(
        source_bank_account_name_or_number: source_bank_account_name_or_number,
        payee_bsb: payee_bsb,
        payee_bank_account_number: payee_bank_account_number,
        amount: amount
      )
      driver.get(PAY_ANYONE_PAGE_URL)
      fill_in_payment(source_bank_account_name_or_number, payee_bsb, payee_bank_account_number, note, amount)
      submit_payment(FORM_SELECTOR)
    end

    private

    def initialize(source_bank_account_name_or_number: nil, payee_bsb: nil, payee_bank_account_number: nil, note: nil, amount: nil)
      @source_bank_account_name_or_number = source_bank_account_name_or_number
      @payee_bsb = payee_bsb
      @payee_bank_account_number = payee_bank_account_number
      @note = note
      @amount = amount
    end

    def fill_in_payment(source_bank_account_name_or_number, payee_bsb, payee_bank_account_number, note, amount)
      choose_account(payment_form, source_bank_account_name_or_number)
      choose_payee(payment_form, payee_bsb, payee_bank_account_number)
      enter(form(FORM_SELECTOR, '#amount').find_element(css: '#amount'), amount)
      enter(payment_form.find_element(css: '#reference'), note) if note
    end

    def payment_form
      form(FORM_SELECTOR, '#toSavedPayee')
    end

    def choose_payee(form, payee_bsb, payee_bank_account_number)
      choose(form, 'toSavedPayee', "the saved payee #{payee_bsb} #{payee_bank_account_number}") do |lines|
        payee?(lines, payee_bsb, payee_bank_account_number)
      end
    end

    # predicate methods

    def payee?(lines, payee_bsb, payee_bank_account_number)
      bsb, account_number = lines.detect{|line| line.match?(/\A\d{3}-\d{3} \d+\z/)}.to_s.split
      [bsb, account_number].map{|number| number.to_s.delete('^0-9')} == [payee_bsb, payee_bank_account_number].map{|number| number.delete('^0-9')}
    end
  end
end
