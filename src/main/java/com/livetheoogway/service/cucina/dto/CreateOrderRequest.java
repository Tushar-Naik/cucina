package com.livetheoogway.service.cucina.dto;

import javax.validation.constraints.Min;
import javax.validation.constraints.NotEmpty;
import javax.validation.constraints.NotNull;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
public class CreateOrderRequest {

    @NotNull
    @NotEmpty
    private String customerName;

    @NotNull
    @NotEmpty
    private String item;

    @Min(1)
    private int quantity;
}
