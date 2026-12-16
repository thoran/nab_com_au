# test/NabComAu/Bpay_test.rb

require_relative '../helper'

describe NabComAu::Bpay do
  PAYMENT = {
    source_bank_account_name_or_number: '123456789',
    biller_name_or_code: '1234',
    customer_reference_number: '5678',
    amount: '1.00'
  }

  ACCOUNTS = [
    "Everyday\n083-001 123456789\n$\n10.00",
    "Savings\n083-001 987654321\n$\n20.00"
  ]

  BILLERS = [
    "Electricity\nBiller code: 0000001234\nCRN: 5678",
    "Water\nBiller code: 0000009999\nCRN: 1111"
  ]

  # A Bpay on a stand-in BPAY page, with the accounts and billers given, refused with the alert given, if any.
  def bpay(payment: {}, accounts: ACCOUNTS, billers: BILLERS, alert: nil)
    elements = {
      '#fromAccount' => StandInElement.new,
      '#fromAccount-listbox [role=option]' => accounts.map{|text| StandInElement.new(text: text)},
      '#toSavedBiller' => StandInElement.new,
      '#toSavedBiller-listbox [role=option]' => billers.map{|text| StandInElement.new(text: text)},
      '#referenceInput' => StandInElement.new,
      '#amountInput' => StandInElement.new,
      '#paymentForm-next' => StandInElement.new,
      '#paymentConfirm-payNow' => (alert ? nil : StandInElement.new),
      '[role=alert]' => (alert && StandInElement.new(text: alert)),
      '#paymentReceipt-makeAnotherPayment' => StandInElement.new,
      'dt' => ['Confirmation number', 'Created'].map{|text| StandInElement.new(text: text)},
      'dt + dd' => ["H 0 1 2 3\nH0123", 'Thursday, 17 December 2026'].map{|text| StandInElement.new(text: text)}
    }
    bpay = NabComAu::Bpay.new(**payment)
    bpay.driver = stand_in_driver('nab-bpay', StandInForm.new(elements))
    [bpay, elements]
  end

  def clicked(elements, list)
    elements[list].select(&:clicked?).map(&:text)
  end

  def paid?(elements)
    !!elements['#paymentConfirm-payNow']&.clicked?
  end

  describe "#pay" do
    it "goes to NAB's BPAY page" do
      bpay, _elements = bpay()
      bpay.pay(**PAYMENT)
      _(bpay.driver.urls).must_equal ['https://ib.nab.com.au/secure/digital/bill-payment']
    end

    it "pays from the account numbered, to the biller with that code, the reference and amount given" do
      bpay, elements = bpay()
      bpay.pay(**PAYMENT)
      _(clicked(elements, '#fromAccount-listbox [role=option]')).must_equal [ACCOUNTS[0]]
      _(clicked(elements, '#toSavedBiller-listbox [role=option]')).must_equal [BILLERS[0]]
      _(elements['#referenceInput'].typed).must_equal ['5678']
      _(elements['#amountInput'].typed).must_equal ['1.00']
      _(elements['#paymentForm-next'].clicked?).must_equal true
      _(paid?(elements)).must_equal true
    end

    it "chooses an account by name" do
      bpay, elements = bpay()
      bpay.pay(**PAYMENT, source_bank_account_name_or_number: 'Savings')
      _(clicked(elements, '#fromAccount-listbox [role=option]')).must_equal [ACCOUNTS[1]]
    end

    it "chooses an account by its BSB and number, dashed or not" do
      bpay, elements = bpay()
      bpay.pay(**PAYMENT, source_bank_account_name_or_number: '083-001 987-654-321')
      _(clicked(elements, '#fromAccount-listbox [role=option]')).must_equal [ACCOUNTS[1]]
    end

    it "chooses a biller by name, whatever its case" do
      bpay, elements = bpay()
      bpay.pay(**PAYMENT, biller_name_or_code: 'water')
      _(clicked(elements, '#toSavedBiller-listbox [role=option]')).must_equal [BILLERS[1]]
    end

    it "returns the receipt's confirmation number" do
      bpay, _elements = bpay()
      _(bpay.pay(**PAYMENT)).must_equal 'H0123'
    end

    it "chooses a biller by its code, whatever zeros lead it" do
      bpay, elements = bpay()
      bpay.pay(**PAYMENT, biller_name_or_code: '009999')
      _(clicked(elements, '#toSavedBiller-listbox [role=option]')).must_equal [BILLERS[1]]
    end

    it "chooses between billers sharing a code by the CRN" do
      billers = ["Home\nBiller code: 0000001234\nCRN: 1111", "Holiday house\nBiller code: 0000001234\nCRN: 5678"]
      bpay, elements = bpay(billers: billers)
      bpay.pay(**PAYMENT)
      _(clicked(elements, '#toSavedBiller-listbox [role=option]')).must_equal [billers[1]]
    end

    it "chooses between billers sharing a name by the CRN" do
      billers = ["Council\nBiller code: 0000001234\nCRN: 1111", "Council\nBiller code: 0000005555\nCRN: 5678"]
      bpay, elements = bpay(billers: billers)
      bpay.pay(**PAYMENT, biller_name_or_code: 'Council')
      _(clicked(elements, '#toSavedBiller-listbox [role=option]')).must_equal [billers[1]]
    end

    it "raises, without paying, where the account isn't in the list" do
      bpay, elements = bpay()
      error = _{bpay.pay(**PAYMENT, source_bank_account_name_or_number: 'Cheque')}.must_raise RuntimeError
      _(error.message).must_equal "Can't find the account Cheque."
      _(paid?(elements)).must_equal false
    end

    it "raises, without paying, where the biller isn't saved" do
      bpay, elements = bpay()
      error = _{bpay.pay(**PAYMENT, biller_name_or_code: '4321')}.must_raise RuntimeError
      _(error.message).must_equal "Can't find the saved biller 4321."
      _(paid?(elements)).must_equal false
    end

    it "raises, without paying, where billers share a code and none has the CRN" do
      billers = ["Home\nBiller code: 0000001234\nCRN: 1111", "Holiday house\nBiller code: 0000001234\nCRN: 2222"]
      bpay, elements = bpay(billers: billers)
      _{bpay.pay(**PAYMENT)}.must_raise RuntimeError
      _(paid?(elements)).must_equal false
    end

    it "raises with NAB's message where NAB refuses the form" do
      bpay, _elements = bpay(alert: "Almost there\nAmount\nThe amount is less than the minimum accepted by the biller")
      error = _{bpay.pay(**PAYMENT)}.must_raise RuntimeError
      _(error.message).must_equal 'Almost there Amount The amount is less than the minimum accepted by the biller'
    end

    PAYMENT.each_key do |name|
      it "says #{name} is missing, before going to the page" do
        bpay, _elements = bpay()
        error = _{bpay.pay(**PAYMENT, name => nil)}.must_raise ArgumentError
        _(error.message).must_equal "#{name} is missing."
        _(bpay.driver.urls).must_be_empty
      end
    end

    it "says all of what's missing at once" do
      bpay, _elements = bpay()
      error = _{bpay.pay(**PAYMENT, customer_reference_number: nil, amount: nil)}.must_raise ArgumentError
      _(error.message).must_equal 'customer_reference_number, amount are missing.'
    end

    it "takes the payment given to new()" do
      bpay, elements = bpay(payment: PAYMENT)
      bpay.pay
      _(elements['#referenceInput'].typed).must_equal ['5678']
      _(paid?(elements)).must_equal true
    end
  end
end
