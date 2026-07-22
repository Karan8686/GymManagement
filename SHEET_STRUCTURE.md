# Google Sheets Column Configuration

## Your Gym Membership Sheet Structure

This document explains how the app maps your Google Sheet columns to the Member model.

### Actual Google Sheet Columns

| Column | Name | Type | Description |
|--------|------|------|-------------|
| A | Sr_No | Text | Member Serial Number / ID |
| B | Name | Text | Member Full Name |
| C | Phone_No | Text | Member Phone Number |
| D | Weight_Month | Number | Weight tracking for monthly membership |
| E | Weight_Quarterly | Number | Weight tracking for quarterly membership |
| F | Weight_HalfYear | Number | Weight tracking for half-year membership |
| G | Weight_Yearly | Number | Weight tracking for yearly membership |
| H | Cardio_Weight_Month | Number | Cardio weight for monthly membership |
| I | Cardio_Weight_Quarterly | Number | Cardio weight for quarterly membership |
| J | Cardio_Weight_HalfYear | Number | Cardio weight for half-year membership |
| K | Cardio_Weight_Yearly | Number | Cardio weight for yearly membership |
| L | Start_Date | Date | Member joining date (ISO 8601 or DD-MM-YYYY) |
| M | Months | Number | Duration of membership in months |
| N | Expiery Date | Date | Membership expiry date (ISO 8601 or DD-MM-YYYY) |

### How the App Uses These Columns

1. **Member Identification**: Sr_No, Name, Phone_No
2. **Weight Tracking**: Weight_Month, Weight_Quarterly, Weight_HalfYear, Weight_Yearly
3. **Cardio Tracking**: Cardio_Weight_Month, Cardio_Weight_Quarterly, Cardio_Weight_HalfYear, Cardio_Weight_Yearly
4. **Membership Duration**: Start_Date, Months, Expiery Date

### Member Model Fields

The app automatically maps sheet columns to Member properties:

```dart
Member {
  id: Sr_No
  name: Name
  contactNumber: Phone_No
  joiningDate: Start_Date
  membershipExpiryDate: (calculated from Start_Date + Months)
  data: {
    'Weight_Month': Weight_Month,
    'Weight_Quarterly': Weight_Quarterly,
    'Weight_HalfYear': Weight_HalfYear,
    'Weight_Yearly': Weight_Yearly,
    'Cardio_Weight_Month': Cardio_Weight_Month,
    'Cardio_Weight_Quarterly': Cardio_Weight_Quarterly,
    'Cardio_Weight_HalfYear': Cardio_Weight_HalfYear,
    'Cardio_Weight_Yearly': Cardio_Weight_Yearly,
    'Months': Months,
  }
}
```

### Features Supported

✅ Member CRUD operations (Create, Read, Update, Delete)
✅ Weight tracking for different membership tiers
✅ Cardio weight tracking
✅ Membership duration management
✅ Automatic expiry date calculation
✅ Search and filter members
✅ Payment tracking

### Date Format Support

The app supports dates in these formats:
- ISO 8601: `2024-11-14`
- Custom format: `14-11-2024` (DD-MM-YYYY)

### Adding New Members

When adding a new member through the app, fill in:
- **Name**: Member's full name
- **Phone_No**: Contact number
- **Start_Date**: Joining date
- **Months**: Membership duration
- Weight and Cardio columns as applicable

The **Expiery Date** is automatically calculated from Start_Date + Months.

### Updating Existing Data

The app stores additional tracking data in the `data` map, preserving all custom columns from your sheet.
