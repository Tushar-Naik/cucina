package com.livetheoogway.service.cucina.resource;

import com.livetheoogway.service.cucina.dto.CreateOrderRequest;
import com.livetheoogway.service.cucina.entity.Order;
import io.appform.dropwizard.sharding.dao.LookupDao;
import javax.validation.Valid;
import javax.ws.rs.Consumes;
import javax.ws.rs.GET;
import javax.ws.rs.NotFoundException;
import javax.ws.rs.POST;
import javax.ws.rs.Path;
import javax.ws.rs.PathParam;
import javax.ws.rs.Produces;
import javax.ws.rs.WebApplicationException;
import javax.ws.rs.core.MediaType;
import javax.ws.rs.core.Response;

import java.util.Date;
import java.util.Optional;
import java.util.UUID;

@Path("/orders")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
public class OrderResource {

    private final LookupDao<Order> orderDao;

    public OrderResource(final LookupDao<Order> orderDao) {
        this.orderDao = orderDao;
    }

    @POST
    public Order createOrder(@Valid final CreateOrderRequest request) {
        final Order order = Order.builder()
                .orderId(UUID.randomUUID().toString())
                .customerName(request.getCustomerName())
                .item(request.getItem())
                .quantity(request.getQuantity())
                .createdAt(new Date())
                .build();
        try {
            final Optional<Order> saved = orderDao.save(order);
            return saved.orElseThrow(() -> new WebApplicationException("Failed to save order",
                                                                       Response.Status.INTERNAL_SERVER_ERROR));
        } catch (WebApplicationException e) {
            throw e;
        } catch (Exception e) {
            throw new WebApplicationException("Error creating order: " + e.getMessage(),
                                              Response.Status.INTERNAL_SERVER_ERROR);
        }
    }

    @GET
    @Path("/{orderId}")
    public Order getOrder(@PathParam("orderId") final String orderId) {
        try {
            final Optional<Order> order = orderDao.get(orderId);
            return order.orElseThrow(() -> new NotFoundException("Order not found: " + orderId));
        } catch (NotFoundException e) {
            throw e;
        } catch (Exception e) {
            throw new WebApplicationException("Error retrieving order: " + e.getMessage(),
                                              Response.Status.INTERNAL_SERVER_ERROR);
        }
    }
}
