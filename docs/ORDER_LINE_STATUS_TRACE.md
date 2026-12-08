# Order line status: how "Order Received By Plant", "Dispatched" etc. are worked out

This traces what happens when a user clicks an order in the Bulk, DTM, Labdip
or Sampling tab: which JDE APIs are called, what JDE sends back, which lines
are kept, and how each line's status text is decided.

> **Short answer:** the status text is **not** sent by JDE as text. JDE's
> orchestration `ORCH5542002_GetOrderDetail` returns, for every line, a work
> order status code (`WOStatus`), the work order type (`WorkOrderType`) and an
> invoice number (`Invoice`). The app turns these into text in
> `OrderDetailLine.status` (`lib/api/order_detail_line.dart`) and, once a line
> is invoiced, shows **Dispatched** instead (in each tab's controller).

---

## 1. The whole flow at a glance

```
Tab opens / Refresh
  └─ OrdersController._refreshOrders()            lib/orders/orders_controller.dart
       └─ Api.fetchOrders()                        lib/api/api.dart:1704
            POST /orchestrator/ORCH5542001_GetOrderStatus   (order headers)
       └─ each tab keeps its own orders: isListOrder()     (per tab, see §3)

User clicks an order
  └─ <Tab>Controller.selectOrder() → refreshSelectedOrderDetails()
       └─ Api.fetchOrderDetails()                  lib/api/api.dart:1783
            POST /orchestrator/ORCH5542002_GetOrderDetail   (order lines)
            → OrderDetailLine per line (WOStatus, WorkOrderType, Invoice …)
       └─ Labdip only: Api.fetchLabdipTableRows()  lib/api/api.dart:2001
            POST /v2/dataservice  table F5630111      (final shade per work order)

Order Details table
  └─ lines shown = the tab's "primary" lines        (per tab, see §5)
  └─ status per line = OrderDetailLine.status        (WOStatus → text, §6)
                       or "Dispatched" if invoiced   (§7)
  └─ status chips = count of lines per status        (OrderStatusPanel)
```

---

## 2. API 1: order list (headers): `ORCH5542001_GetOrderStatus`

Called by `Api.fetchOrders()` (`lib/api/api.dart:1704`) from
`OrdersController._refreshOrders()` when the orders load or are refreshed.

**Request**

```json
POST /orchestrator/ORCH5542001_GetOrderStatus
{
  "SoldTo": "<customer sold-to number>",
  "FromOrderDate": "MM/dd/yyyy",   // default: 180 days ago
  "ToOrderDate": "MM/dd/yyyy"      // today
}
```

**Response** is a list `GetOrderStatus`, one row per order. The fields the app reads,
mapped into `OrderHeaderLine`:

| JDE field | App field | Used for |
|---|---|---|
| `OrderNumber` | `orderNumber` | which order; sent to ORCH5542002 |
| `OrTy` | `orderType` | `SO` / `SW` / `LD` / `SA`; decides the tab |
| `OrderCo` | `orderCompany` | sent to ORCH5542002 |
| `OrderDate` | `orderDate` | list / date filters |
| `OrderReference` | `orderReference` | B2B order number (e.g. `B2BB26…`); Bulk uses it to pick its lines |
| `DTMOrderYN` | `isDTM` | `Y`/`1`/`2`/`3` = DTM-type order |
| `OrderStatus` | `orderStatus` | order-level status in the summary panel |
| `HoldCode` | `holdCode` | "Hold" in the summary panel |
| `QuantityOrdered/Shipped/Canceled/BackOrder`, `OrderAmount`, `ShipTo`, `CustomerPO`, `MerchandiserName` | same names | summary panel |

This API gives the **order-level** status only. Line statuses come from API 2.

---

## 3. Which tab an order goes to (`isListOrder`)

| Tab | Condition (from ORCH5542001 row) | Code |
|---|---|---|
| Bulk | `OrTy` is `SW` or `SO`, and **not** `isDTM` | `bulk_controller.dart:64` |
| DTM | `OrTy` is `SW` or `SO`, and `isDTM` | `dtm_controller.dart:64` |
| Labdip | `OrTy` is `LD` | `labdip_controller.dart` (`isListOrder`) |
| Sampling | `OrTy` is `SA` and `isDTM` | `sampling_controller.dart:55` |

---

## 4. API 2: order lines: `ORCH5542002_GetOrderDetail`

Called by `Api.fetchOrderDetails()` (`lib/api/api.dart:1783`) when an order is
clicked (`refreshSelectedOrderDetails()` in each tab's controller). Also used,
cached, by the shade / buyer search on the order lists
(`OrdersController._orderDetailLinesOf`).

**Request**

```json
POST /orchestrator/ORCH5542002_GetOrderDetail
{
  "Order Number": 26111668,     // OrderNumber from ORCH5542001
  "OrderType": "SO",            // OrTy
  "OrderCompany": "00001"       // OrderCo
}
```

**Response**: list `OrderDetail`. JDE returns **more lines than the user
ordered**: the ordered lines plus lines JDE adds later (the final / permanent
shade lines, invoiced lines). Each entry is mapped to `OrderDetailLine`
(`lib/api/order_detail_line.dart`):

| JDE field | App field | Role in status |
|---|---|---|
| `Order`, `Type`, `Company`, `Line Number` | `orderNumber`, `orderType`, `company`, `lineNumber` | identify the line; **`Type` is checked in `status`** |
| `Item` | `item` | `"<Article> <UOM> <Shade>"`; matches invoiced lines |
| **`WOStatus`** | **`woStatus`** | **status code of the line's work order → status text** |
| **`WorkOrderType`** | **`workOrderType`** | `W4` / `W6` / `W8`; **checked in `status`** |
| **`WorkOrder`** | **`workOrderNumber`** | links the line to its final shade line / F5630111 row |
| **`Invoice`** | **`invoiceNumber`** | **> 0 = invoiced → "Dispatched"** |
| `Catalog Name` | `catalogName` | ends with the work order number on the **final shade** line (DTM / Sampling) |
| `OrderLineReference` | `orderLineReference` | B2B order number on the line; Bulk keeps lines matching the order's `OrderReference` |
| `Quantity Ordered/Shipped/Canceled/Backordered` | same | table columns |
| `Unit Price`, `Extended Price` | same | table columns / totals |
| `Next Status` / `Next Status Desc`, `Last Status` / `Last Status Desc` | `nextStatus…`, `lastStatus…` | read but **not** used for the status text today |
| `Description2` | `userComment` | Remark column |
| `End Use` | `buyerCode` | Buyer |
| `Print Message` | `lightSource1` | Light Source 1 |
| `Date Shipped`, `Date Invoiced`, `Invoice Type`, `Invoice Company`, `ShipToAttention` | same | invoices / dispatch info |

**Shape of a response (example values, for illustration):**

```json
{
  "OrderDetail": [
    {
      "Company": "00001", "Order": 26111668, "Type": "SW", "Line Number": 1.0,
      "Item": "A123 CN SWT00451",
      "Description2": "D65 | urgent",
      "WorkOrder": 5512345, "WorkOrderType": "W4", "WOStatus": "20",
      "Catalog Name": "", "OrderLineReference": "B2BD26111668",
      "Quantity Ordered": 10, "Invoice": 0, "Unit Price": 0,
      "Next Status": "540", "Last Status": "520"
    },
    {
      "Company": "00001", "Order": 26111668, "Type": "SW", "Line Number": 2.0,
      "Item": "A123 CN 70412",
      "Catalog Name": "PERM 5512345",
      "WorkOrder": 0, "WOStatus": "", "Invoice": 0
    },
    {
      "Item": "A123 CN 70412", "Invoice": 90012345, "Quantity Shipped": 10,
      "Unit Price": 120.5, "Extended Price": 1205.0
    }
  ]
}
```

In a **debug run** (`flutter run`) the first raw line JDE returns is printed to
the console as `[ORDERS] Order <no>, raw first line: {...}`. Use it to see
the real field values.

---

## 5. Which lines the table shows (the "primary" lines)

Because JDE also returns final-shade and invoice lines, each tab first picks
the lines the user actually ordered.

| Tab | Lines shown | Code |
|---|---|---|
| **Bulk** | lines whose `OrderLineReference` = the order's `OrderReference` (B2B no.); of those, the ones with a work order (`WorkOrder > 0` and `WorkOrderType` set). Until JDE makes work orders, all matching lines | `BulkController.primaryOrderDetailLines`, `bulk_controller.dart:204` |
| **DTM** | lines whose `Item` has 3 parts and a shade starting `SWT` (the swatch lines) | `DtmController.primaryOrderDetailLines`, `dtm_controller.dart` |
| **Labdip** | every line JDE returns | `LabdipController.statusFilterLines`, `labdip_controller.dart:137` |
| **Sampling** | lines with an empty `Catalog Name`; of those, the ones with `WorkOrder > 0` (else all of them) | `SamplingController.primaryOrderDetailLines` |

**Final (permanent) shade line** (DTM, Sampling): the line whose
`Catalog Name` ends with the ordered line's `WorkOrder` number
(`getPermanentShadeLine`). Sampling also falls back to a line with the same
work order number / item. Its `Item` shade (3rd part) is the **Final Shade**
column, and its invoices decide "Dispatched".

**Labdip final shade** comes from another call (§8), not from these lines.

---

## 6. Status text from `WOStatus`: `OrderDetailLine.status`

`lib/api/order_detail_line.dart:47`. The getter checks **order type + work
order type**, then maps the **`WOStatus`** code:

| Order type (`Type`) | Work order type | `WOStatus` 10 | 15 / 20 | 41 | anything else |
|---|---|---|---|---|---|
| `LD` (Labdip) | `W6` | Order Received By Branch | Order Received By Plant | **Dispatched By Plant** | In Progress |
| `SW` (DTM) | `W4` | Order Received By Branch | Order Received By Plant | (In Progress) | In Progress |
| `SA` (Sampling), with empty `Catalog Name` | `W8` | Order Received By Branch | Order Received By Plant | (In Progress) | In Progress |
| anything else | n/a | **Unknown** | | | |

So a line shows e.g. **"Order Received By Plant"** when JDE returns
`"WOStatus": "15"` or `"20"` for it, with the matching order type and work
order type.

---

## 7. "Dispatched": overrides the `WOStatus` text once invoiced

A line counts as invoiced when ORCH5542002 has a line with the **same `Item`**
and **`Invoice` > 0** (`getInvoicedLines(item)`).

| Tab | Shows "Dispatched" when | Otherwise | Code |
|---|---|---|---|
| Bulk | the line's own `Item` is invoiced | `status` (§6) | `bulk_controller.dart:241` (`displayStatusOf`), `bulk_order_details_view.dart:277` |
| DTM | the **final shade line's** `Item` is invoiced | final shade line's `status`; before a final shade exists, the swatch line's own `status` | `DtmController.lineValuesOf`, `dtm_controller.dart` |
| Sampling | the **final shade line's** `Item` is invoiced | the line's own `status` | `SamplingController.displayStatusOf`, `sampling_controller.dart:370` |
| Labdip | never by invoice; only `WOStatus 41` → "Dispatched By Plant" | `status` | n/a |

The same invoiced lines give the **Quantity Shipped**, **Unit Price**, **Total
Price** and **Invoice** columns (DTM / Sampling / Bulk).

---

## 8. Labdip extra call: final shade from table F5630111

After the lines load, `LabdipController._refreshLabdipTableRows()` calls
`Api.fetchLabdipTableRows()` (`lib/api/api.dart:2001`) with all the lines'
work order numbers:

```json
POST /v2/dataservice
{
  "targetName": "F5630111", "targetType": "table",
  "dataServiceType": "BROWSE", "maxPageSize": "No Max",
  "returnControlIDs": "F5630111.WCP3|F5630111.REFERENC|F5630111.DOCO",
  "query": { "autoFind": true, "condition": [
    { "controlId": "F5630111.DOCO", "operator": "LIST",
      "value": [ { "specialValueId": "LITERAL", "content": 5512345 } ] }
  ] }
}
```

Response `fs_DATABROWSE_F5630111.data.gridData.rowset[]`:

| Column | App field | Shown as |
|---|---|---|
| `F5630111_DOCO` | `workOrderNumber` | matches the line's `WorkOrder` |
| `F5630111_WCP3` | `permanentShade` | **Final Shade** column |
| `F5630111_REFERENC` | `reference` | shown after the final shade |

This affects the Final Shade column only, **not** the status.

---

## 9. Status chips and the order summary

`OrderStatusPanel` (`lib/common/order_status_panel.dart`):

* **Header values** (status, hold, quantities, amount) come from the
  ORCH5542001 row (§2).
* **Chips** ("Order Received By Plant 2", "Dispatched 3", …) are a count of
  the table's lines by the status from §6 / §7
  (`lineStatusCounts`: Bulk / DTM controllers, or `OrderLineStatusFilter` for
  Labdip / Sampling). Clicking a chip filters the table to that status.

---

## 10. JDE tables behind the orchestrations (to confirm with the JDE team)

The app only sees the orchestration outputs. The JDE side is not in this repo,
so the table names below are **likely sources inferred from standard JDE
field names. The JDE team should confirm them.**

| Output | Likely JDE source |
|---|---|
| ORCH5542001 order headers (`OrderNumber`, `OrTy`, `OrderStatus`, `HoldCode`, …) | Sales Order Header **F4201** (+ custom flags e.g. `DTMOrderYN`) |
| ORCH5542002 lines (`Item`, quantities, `Next Status`/`Last Status`, `Invoice`, prices) | Sales Order Detail **F4211** / history **F42119** |
| `WorkOrder`, `WorkOrderType`, **`WOStatus`** | Work Order Master **F4801** (work order number DOCO, type DCTO, status SRST) linked to the sales order line |
| Labdip final shade | custom table **F5630111** (confirmed: called directly by the app) |
| Buyer names, feedbacks | User Defined Codes / Supplemental Data **F00092** (called directly by the app) |

Questions for the JDE team:

1. Exactly which table / field is `WOStatus` (F4801 `SRST`?), and how is the
   work order linked to the sales order line?
2. Full list of `WOStatus` codes per work order type (`W4`, `W6`, `W8`) and
   their meaning. The app only maps 10, 15, 20 and 41.
3. Which work order type / status do **Bulk** (`SO`/`SW`, not DTM) lines get?
   The app has no Bulk case, so before invoicing they show **Unknown**.
4. A portal DTM order created as `SO` (not `SW`) also falls to **Unknown**
   because the DTM case checks `SW` only. Should it map the same as `SW`?

---

## 11. Known gaps

| Case | Shows | Why |
|---|---|---|
| Bulk line, not invoiced yet | Unknown | `status` has no Bulk (`SO`/non-DTM `SW` without `W4`) case |
| DTM order created by JDE as `SO` | Unknown | DTM case requires `Type` = `SW` |
| Any `WOStatus` other than 10 / 15 / 20 (/ 41 Labdip) | In Progress | only these codes are mapped |
| DTM / Sampling line dispatched but not invoiced in JDE yet | Order Received By Plant / In Progress | "Dispatched" needs an invoiced line |

## 12. Files

| File | What |
|---|---|
| `lib/api/api.dart`: `fetchOrders` (1704), `fetchOrderDetails` (1783), `fetchLabdipTableRows` (2001) | API calls and response mapping |
| `lib/api/order_detail_line.dart` | `OrderDetailLine` and the `status` getter (WOStatus → text) |
| `lib/api/order_header_line.dart` | `OrderHeaderLine` (ORCH5542001 row) |
| `lib/orders/orders_controller.dart` | loads the order list; cached line search |
| `lib/bulk/bulk_controller.dart`, `lib/dtm/dtm_controller.dart`, `lib/labdip/labdip_controller.dart`, `lib/sampling/sampling_controller.dart` | tab filters, primary lines, final shade lines, Dispatched, chips |
| `lib/orders/order_line_status_filter.dart` | status chips for Labdip / Sampling |
| `lib/common/order_status_panel.dart` | order summary + status chips |
| `lib/*/…_order_details_view.dart` | the Order Details tables |
