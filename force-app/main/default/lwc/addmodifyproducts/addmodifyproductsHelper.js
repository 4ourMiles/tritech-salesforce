export function sortProductFamily(productFam, bundle, fieldName, order, forLabour) {
    
  

    if(order == 'asce'){
       //added labour check incase 'All' is sorted
        let famIdx = bundle.groupedLineItems.findIndex(
            group => group.productFamilyName == productFam && group.isLabour == forLabour
        );

        let famLI = bundle.groupedLineItems[famIdx]["lineItems"];
        console.log('famLI->', JSON.parse(JSON.stringify(famLI)));
        let sortedLI;
        //sorting works differently for alphabets and numbers.
        if(fieldName == 'productName' || fieldName == 'productDescription' || fieldName == 'productFamilyName' || fieldName == 'prefix'){
            sortedLI = famLI.sort((a,b) => {

                    const valueA = a[fieldName] || ""; // Fallback to empty string if null/undefined
                    const valueB = b[fieldName] || ""; // Fallback to empty string if null/undefined
                 return valueA.localeCompare(valueB);  
                }
                 );
        }else{
            sortedLI = famLI.sort((a,b) => a[fieldName] - b[fieldName]);
        }
        console.log('sortedLI->', JSON.parse(JSON.stringify(sortedLI)));
        bundle.groupedLineItems[famIdx]["lineItems"] = sortedLI;
    }else if(order == 'desc'){
        //added labour check incase 'All' is sorted
        let famIdx = bundle.groupedLineItems.findIndex(
            group => group.productFamilyName == productFam && group.isLabour == forLabour
        );
        let famLI = bundle.groupedLineItems[famIdx]["lineItems"];
        let sortedLI;
        //sorting works differently for alphabets and numbers.
        if(fieldName == 'productName' || fieldName == 'productDescription'  || fieldName == 'productFamilyName' || fieldName == 'prefix'){
            //sortedLI = famLI.sort((a,b) =>   b[fieldName].localeCompare(a[fieldName])  );
            sortedLI = famLI.sort((a,b) => {

                const valueA = a[fieldName] || ""; // Fallback to empty string if null/undefined
                const valueB = b[fieldName] || ""; // Fallback to empty string if null/undefined
              return valueB.localeCompare(valueA);  
            }
             );
        }else{
            sortedLI = famLI.sort((a,b) => b[fieldName] - a[fieldName]);
        }
        
        console.log('sortedLI->', JSON.parse(JSON.stringify(sortedLI)));
        bundle.groupedLineItems[famIdx]["lineItems"] = sortedLI;
    }

    return bundle;
    
}