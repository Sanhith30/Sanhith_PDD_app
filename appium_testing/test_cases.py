"""Run actual UI checks. Catalogue rows are never counted as executions."""
from time import perf_counter
import config
from driver import get_driver, close_driver
from pages import SplashPage


def run_web_suite():
    driver = get_driver()
    try:
        start = perf_counter()
        driver.get(config.target_url)
        visible = SplashPage(driver).is_splash_visible()
        return [dict(id="SMOKE-001", module="Startup", test_type="UI",
                     platform="Web", description="Application branding visible on startup",
                     status="PASS" if visible else "FAIL",
                     duration=round(1000 * (perf_counter() - start)),
                     logs="Branding found" if visible else "Branding missing")]
    finally:
        close_driver(driver)
