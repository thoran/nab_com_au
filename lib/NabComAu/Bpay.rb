# NabComAu/Bpay.rb
# NabComAu::Bpay

# Notes:
# 1. A biller is one of those saved, NAB's BPAY page offering no other without adding it first.
# 2. A biller's option is its name, its biller code, and its CRN, so as where billers share a code the CRN given chooses between them.
# 3. NAB shows biller codes padded with zeros to ten digits, so as a code is matched whatever zeros lead it.

module NabComAu
  class Bpay < NabComAu::Account
    BILL_PAYMENT_PAGE_URL = 'https://ib.nab.com.au/secure/digital/bill-payment'
    FORM_SELECTOR = 'nab-bpay'

    def initialize(source_bank_account_name_or_number: nil, biller_name_or_code: nil, customer_reference_number: nil, amount: nil)
      @source_bank_account_name_or_number = source_bank_account_name_or_number
      @biller_name_or_code = biller_name_or_code
      @customer_reference_number = customer_reference_number
      @amount = amount
    end

    def pay(source_bank_account_name_or_number: nil, biller_name_or_code: nil, customer_reference_number: nil, amount: nil)
      source_bank_account_name_or_number ||= @source_bank_account_name_or_number
      biller_name_or_code ||= @biller_name_or_code
      customer_reference_number ||= @customer_reference_number
      amount ||= @amount
      validate_args(
        source_bank_account_name_or_number: source_bank_account_name_or_number,
        biller_name_or_code: biller_name_or_code,
        customer_reference_number: customer_reference_number,
        amount: amount
      )
      driver.get(BILL_PAYMENT_PAGE_URL)
      fill_in_bill_payment(source_bank_account_name_or_number, biller_name_or_code, customer_reference_number, amount)
      submit_payment(FORM_SELECTOR)
    end

    private

    def fill_in_bill_payment(source_bank_account_name_or_number, biller_name_or_code, customer_reference_number, amount)
      choose_account(bill_payment_form, source_bank_account_name_or_number)
      choose_biller(bill_payment_form, biller_name_or_code, customer_reference_number)
      enter(form(FORM_SELECTOR, '#referenceInput').find_element(css: '#referenceInput'), customer_reference_number)
      enter(bill_payment_form.find_element(css: '#amountInput'), amount)
    end

    def bill_payment_form
      form(FORM_SELECTOR, '#toSavedBiller')
    end

    def choose_biller(form, biller_name_or_code, customer_reference_number)
      matching = open_options(form, 'toSavedBiller').select{|option| biller?(option_lines(option), biller_name_or_code)}
      only_match(with_crn(matching, customer_reference_number), "the saved biller #{biller_name_or_code}").click
    end

    def biller?(lines, biller_name_or_code)
      if biller_name_or_code.match?(/^\d+$/)
        lines.any?{|line| line[/\ABiller code: (\d+)\z/, 1]&.to_i == biller_name_or_code.to_i}
      else
        lines.first.casecmp?(biller_name_or_code)
      end
    end

    def with_crn(billers, customer_reference_number)
      return billers if billers.size < 2
      billers.select{|biller| crn(option_lines(biller)) == customer_reference_number}
    end

    def crn(lines)
      lines.detect{|line| line.start_with?('CRN: ')}&.delete_prefix('CRN: ')
    end
  end
end
