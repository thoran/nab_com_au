# test/NabComAu/Transfer_test.rb

require_relative '../helper'

describe NabComAu::Transfer do
  TRANSFER = {
    source_bank_account_name_or_number: 'Everyday',
    payee_bsb: '062-000',
    payee_bank_account_number: '12345678',
    note: 'Rent',
    amount: '1.00'
  }

  PAYEES = [
    "Landlord\nJ SMITH\n062-000 12345678",
    "Plumber\nPIPES PTY LTD\n033-000 87654321"
  ]

  # A Transfer on a stand-in Pay anyone page, with the payees given, refused with the alert given, if any.
  def transfer(payment: {}, payees: PAYEES, alert: nil)
    elements = {
      '#fromAccount' => StandInElement.new,
      '#fromAccount-listbox [role=option]' => ["Everyday\n083-001 123456789\n$\n10.00"].map{|text| StandInElement.new(text: text)},
      '#toSavedPayee' => StandInElement.new,
      '#toSavedPayee-listbox [role=option]' => payees.map{|text| StandInElement.new(text: text)},
      '#amount' => StandInElement.new,
      '#reference' => StandInElement.new,
      '#paymentForm-next' => StandInElement.new,
      '#paymentConfirm-payNow' => (alert ? nil : StandInElement.new),
      '[role=alert]' => (alert && StandInElement.new(text: alert)),
      '#paymentReceipt-makeAnotherPayment' => StandInElement.new,
      'dt' => ['Confirmation number'].map{|text| StandInElement.new(text: text)},
      'dt + dd' => ['N0123'].map{|text| StandInElement.new(text: text)}
    }
    transfer = NabComAu::Transfer.new(**payment)
    transfer.driver = stand_in_driver('nab-payanyone', StandInForm.new(elements))
    [transfer, elements]
  end

  def clicked(elements, list)
    elements[list].select(&:clicked?).map(&:text)
  end

  def paid?(elements)
    !!elements['#paymentConfirm-payNow']&.clicked?
  end

  describe "#pay" do
    it "goes to NAB's Pay anyone page" do
      transfer, _elements = transfer()
      transfer.pay(**TRANSFER)
      _(transfer.driver.urls).must_equal ['https://ib.nab.com.au/secure/digital/pay-anyone']
    end

    it "pays from the account, to the payee with that BSB and account number, the amount and reference given" do
      transfer, elements = transfer()
      transfer.pay(**TRANSFER)
      _(clicked(elements, '#fromAccount-listbox [role=option]')).must_equal ["Everyday\n083-001 123456789\n$\n10.00"]
      _(clicked(elements, '#toSavedPayee-listbox [role=option]')).must_equal [PAYEES[0]]
      _(elements['#amount'].typed).must_equal ['1.00']
      _(elements['#reference'].typed).must_equal ['Rent']
      _(paid?(elements)).must_equal true
    end

    it "returns the receipt's confirmation number" do
      transfer, _elements = transfer()
      _(transfer.pay(**TRANSFER)).must_equal 'N0123'
    end

    it "chooses the payee whatever dashes or spaces the BSB and account number are given with" do
      transfer, elements = transfer()
      transfer.pay(**TRANSFER, payee_bsb: '033000', payee_bank_account_number: '8765 4321')
      _(clicked(elements, '#toSavedPayee-listbox [role=option]')).must_equal [PAYEES[1]]
    end

    it "leaves the reference to NAB where no note is given" do
      transfer, elements = transfer()
      transfer.pay(**TRANSFER, note: nil)
      _(elements['#reference'].typed).must_be_empty
      _(paid?(elements)).must_equal true
    end

    it "raises, without paying, where the payee isn't saved" do
      transfer, elements = transfer()
      error = _{transfer.pay(**TRANSFER, payee_bank_account_number: '11111111')}.must_raise RuntimeError
      _(error.message).must_equal "Can't find the saved payee 062-000 11111111."
      _(paid?(elements)).must_equal false
    end

    it "raises, without paying, where the BSB is another payee's" do
      transfer, elements = transfer()
      _{transfer.pay(**TRANSFER, payee_bsb: '033-000')}.must_raise RuntimeError
      _(paid?(elements)).must_equal false
    end

    it "raises with NAB's message where NAB refuses the form" do
      transfer, _elements = transfer(alert: "Almost there\nAmount\nThe amount is more than your daily limit")
      error = _{transfer.pay(**TRANSFER)}.must_raise RuntimeError
      _(error.message).must_equal 'Almost there Amount The amount is more than your daily limit'
    end

    TRANSFER.except(:note).each_key do |name|
      it "says #{name} is missing, before going to the page" do
        transfer, _elements = transfer()
        error = _{transfer.pay(**TRANSFER, name => nil)}.must_raise ArgumentError
        _(error.message).must_equal "#{name} is missing."
        _(transfer.driver.urls).must_be_empty
      end
    end

    it "takes the transfer given to new()" do
      transfer, elements = transfer(payment: TRANSFER)
      transfer.pay
      _(elements['#reference'].typed).must_equal ['Rent']
      _(paid?(elements)).must_equal true
    end
  end
end
