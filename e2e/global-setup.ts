import { chromium, FullConfig } from '@playwright/test';

async function globalSetup(config: FullConfig) {
  const browser = await chromium.launch({
    headless: false
  });

  const page = await browser.newPage();

  // Open YOUR Salesforce org login page
  await page.goto(
    'https://orgfarm-61d45ff6de-dev-ed.develop.lightning.force.com/lightning/o/Lead'
  );

  console.log('Please log in to Salesforce in the opened browser.');

  // Wait until you successfully log in and reach Salesforce Lightning
  await page.waitForURL('**/lightning/**', {
    timeout: 120000
  });

  // Save the logged-in session
  await page.context().storageState({
    path: 'playwright/.auth/user.json'
  });

  console.log('Salesforce login session saved successfully!');

  await browser.close();
}

export default globalSetup;