# test/helper.rb

# Notes:
# 1. No browser and no NAB: elements and browsers are stand-ins, which record what's done to them, so as nothing is ever sent anywhere.

require 'minitest/autorun'
require 'minitest-spec-context'

require_relative '../lib/NabComAu/Account'

# An element which records what's typed into it and whether it's been clicked.
class StandInElement
  attr_reader :typed, :text

  def initialize(text: '')
    @text = text
    @typed = []
  end

  def clear; @typed.clear; end
  def send_keys(keys); @typed << keys; end
  def click; @clicked = true; end
  def clicked?; !!@clicked; end
end

# A form inside a shadow root, as NAB's payment pages are: its elements found by CSS selector, any not given being absent.
class StandInForm
  def initialize(elements)
    @elements = elements
  end

  def find_element(selector)
    find_elements(selector).first || raise(Selenium::WebDriver::Error::NoSuchElementError, selector[:css])
  end

  def find_elements(selector)
    selector[:css].split(', ').flat_map{|css| Array(@elements[css])}
  end
end

# A browser which records the pages it's sent to, and holds one form as host_selector's shadow root.
def stand_in_driver(host_selector, form)
  driver = Object.new
  host = Object.new
  host.define_singleton_method(:shadow_root){form}
  driver.define_singleton_method(:get){|url| (@urls ||= []) << url}
  driver.define_singleton_method(:urls){@urls || []}
  driver.define_singleton_method(:find_element){|selector| selector == {css: host_selector} ? host : raise(Selenium::WebDriver::Error::NoSuchElementError)}
  driver
end

# A browser which fails the example if anything asks it to do anything.
def untouchable_driver
  driver = Object.new
  def driver.method_missing(name, *) = raise("The browser was used: #{name}.")
  def driver.respond_to_missing?(*) = true
  driver
end
