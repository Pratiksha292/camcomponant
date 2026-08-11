---
name: salesforce-flow-automation
description: Provides standards and step-by-step configurations for Salesforce Record-Triggered Flows, including Account shipping address updates and Moringa Order address population.
---

# Salesforce Flow Automation Standards

## Overview

This skill provides exact configurations for Record-Triggered Flows (Before Save / Fast Field Updates) on Account and Moringa Order objects.

---

## Pattern 1: Account Shipping Address Copy (`Update Shipping Address - V2`)

### Context & Objective

- **Object:** `Account`
- **Flow Type:** Record-Triggered Flow (`Fast Field Updates` / Before Save)
- **Trigger:** Record is created or updated
- **Goal:** Automatically populate the Shipping Address using Billing Address values before database commit.

### Configuration Steps

1. Set Trigger to **Created or Updated**.
2. Set Optimization to **Fast Field Updates**.
3. Add an **Assignment** element with the following variable mapping:
   - `$Record.ShippingCity` = `$Record.BillingCity`
   - `$Record.ShippingStreet` = `$Record.BillingStreet`
   - `$Record.ShippingState` = `$Record.BillingState`
   - `$Record.ShippingPostalCode` = `$Record.BillingPostalCode`
   - `$Record.ShippingCountry` = `$Record.BillingCountry`

---

## Pattern 2: Moringa Order Address Population (`Update Address in Moringa Order - V1`)

### Context & Objective

- **Object:** `Moringa_Order__c`
- **Flow Type:** Record-Triggered Flow (`Fast Field Updates` / Before Save)
- **Trigger:** Record is created
- **Goal:** Retrieve Customer (Account) address details, concatenate them into a formatted string, and assign the result to `Delivery_Address__c`.

### Configuration Steps

1. Set Trigger to **Created**.
2. Set Optimization to **Fast Field Updates**.
3. Add a **Get Records** element (`Get_Account_Record`):
   - **Object:** `Account`
   - **Filter:** `Id EQUALS $Record.Customer__c`
   - **Selection:** Only the first record.
4. Create a **Formula Resource** (`FullAddressFormula`):
   - Concatenate Account Street, City, State, Postal Code, and Country.
5. Add an **Assignment** element (`Assign_Address`):
   - `$Record.Delivery_Address__c` = `{!FullAddressFormula}`

---

## Execution Guardrails

- Always use **Fast Field Updates** (Before Save) when updating fields on the record that triggered the flow to prevent unnecessary DML operations.
- Do not add an **Update Records** element for same-record updates during Before Save execution.
- Verify field API names before creating or modifying flow elements.
- Use the existing flow pattern and naming conventions whenever applicable.