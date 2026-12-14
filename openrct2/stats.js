registerPlugin({
    name: "save-stats",
    version: "1.0",
    authors: ["dotfiles"],
    type: "local",
    licence: "MIT",
    targetApiVersion: 80,
    main: function () {
        context.setInterval(function () {
            console.log("STATS " + JSON.stringify({
                guests: park.guests,
                cash: park.cash,
                loan: park.bankLoan,
                parkValue: park.value,
                companyValue: park.companyValue,
                rating: park.rating,
                rides: map.rides.length,
                year: date.year,
                month: date.month
            }));
        }, 500);
    }
});
