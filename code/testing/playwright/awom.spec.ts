/**
 * AWOM end-to-end UI tests with the Power Platform Playwright samples toolkit.
 *
 * Where this file goes: copy it into the e2e-tests package of a clone of
 *   https://github.com/microsoft/power-platform-playwright-samples
 * (for example packages/e2e-tests/tests/awom/awom.spec.ts). The repo provides the
 * power-platform-playwright-toolkit package, the storage-state authentication set-up
 * and the Playwright configuration.
 *
 * Run (from packages/e2e-tests):   npx playwright test tests/awom
 * Authenticate first as the test persona (Priya, AWOM Field Technician) using the
 * repo's documented storage-state flow. Never commit storage-state files.
 *
 * Control names follow the AWOM naming convention (scr / gal / btn / txt / drp / lbl).
 */
import { test, expect } from '@playwright/test';
import {
  AppProvider,
  AppType,
  AppLaunchMode,
  LocatorUtils,
} from 'power-platform-playwright-toolkit';

test.describe('AWOM Field Inspector (canvas)', () => {
  test('TC01 home screen lists assets for the technician region', async ({ page, context }) => {
    const app = new AppProvider(page, context);
    await app.launch({ app: 'AWOM Field Inspector', type: AppType.Canvas, mode: AppLaunchMode.Play });

    const canvas = app.getCanvasAppPage();
    await canvas.waitForLoad('galAssets');
    const frame = canvas.getFrame();

    await expect(LocatorUtils.getByControlName(frame, 'galAssets')).toBeVisible();
    await expect(LocatorUtils.getGalleryItem(frame, 'AST-')).not.toHaveCount(0);
  });

  test('TC03 failed inspection raises a submitted work order (R-07)', async ({ page, context }) => {
    const app = new AppProvider(page, context);
    await app.launch({ app: 'AWOM Field Inspector', type: AppType.Canvas, mode: AppLaunchMode.Play });

    const canvas = app.getCanvasAppPage();
    await canvas.waitForLoad('galAssets');
    const frame = canvas.getFrame();
    const control = (name: string) => LocatorUtils.getByControlName(frame, name);

    // Open the first asset's inspection screen
    await control('btnInspect').first().click();
    await canvas.waitForLoad('drpResult');

    // Record a failed inspection
    await control('drpResult').click();
    await frame.getByRole('option', { name: 'Fail' }).click();
    await control('txtReading').locator('input').fill('12.5');
    await control('txtNotes').locator('input, textarea').first().fill('Playwright: bearing noise, seal leaking');

    // R-07: Raise Work Order appears only for Major Issue / Fail
    await expect(control('btnRaiseWorkOrder')).toBeVisible();
    await control('btnSaveInspection').click();
    await control('btnRaiseWorkOrder').click();

    // Create and submit the work order
    await canvas.waitForLoad('txtWoTitle');
    await control('txtWoTitle').locator('input').fill('Replace pump seal (Playwright)');
    await control('btnSubmitWorkOrder').click();

    await expect(control('lblWoStatus')).toContainText('Submitted');
  });
});

test.describe('AWOM Back Office (model-driven)', () => {
  test('TC04 technician cannot read estimated cost (column security)', async ({ page, context }) => {
    const app = new AppProvider(page, context);
    await app.launch({ app: 'AWOM Back Office', type: AppType.ModelDriven, mode: AppLaunchMode.Play });

    const mda = app.getModelDrivenAppPage();
    await mda.navigateToGridView('cu_workorder');
    await mda.grid.waitForGridLoad();
    expect(await mda.grid.getRowCount()).toBeGreaterThan(0);

    await mda.grid.openRecord({ rowNumber: 0 });

    // Column security profile "AWOM Cost Visibility" is not assigned to technicians,
    // so the server returns no value for the secured column.
    const cost = await mda.form.execute((ctx) => ctx.getAttribute('cu_estimatedcost')?.getValue() ?? null);
    expect(cost).toBeNull();
  });
});
