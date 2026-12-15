require "test_helper"

# Capybara 3.40 clears cookies after each test with the DevTools command
# Storage.clearDataForOrigin(origin: "*"), which Chrome 158 and later reject as an
# invalid URL. Clear cookies with Network.clearBrowserCookies instead. Remove this
# once Capybara stops sending "*".
module ChromeCookieResetWorkaround
  private
    def execute_cdp(cmd, params = {})
      return super("Network.clearBrowserCookies") if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super
    end
end
require "capybara/selenium/driver"
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeCookieResetWorkaround)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ]
end
